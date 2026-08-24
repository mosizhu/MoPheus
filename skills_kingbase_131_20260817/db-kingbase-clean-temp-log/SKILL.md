---
name: "db-kingbase-clean-temp-log"
description: "Kingbase临时文件与日志清理技能。核心能力：查询临时文件和日志占用、评估可清理的临时文件、安全清理过期日志、VACUUM日志管理。适用场景：磁盘空间不足时的日志清理、临时文件整理、过期日志归档前清理。禁用场景：不清理当前正在写入的活跃日志、不清理WAL、不删除数据文件。"
version: "v1.0.0"
tags:
  - "db-modify"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
  - name: "retention_days"
    type: "integer"
    required: false
    default: 7
    desc: "日志保留天数（默认7天）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 临时文件与日志清理技能

> 负责Kingbase临时文件和日志的安全清理：临时文件排查、过期日志清理、VACUUM执行、表膨胀整理。遵循「先评估、再清理、后验证」原则。

---

## 一、推理框架：日志清理决策链

```
磁盘空间不足
        |
    定位大文件
    /           \
  数据文件      日志/临时文件
  /              \
扩容建议      评估可清理项
                |
            检查日志年龄
                |
            超保留期?
            /       \
           是       否
           |         |
        执行清理   暂不建议
           |
        验证空间
```

---

## 二、临时文件与日志占用查询

```sql
-- 查看临时文件统计
SELECT 
    datname,
    temp_files,
    sys_size_pretty(temp_bytes) AS temp_size
FROM sys_stat_database
WHERE temp_files > 0
ORDER BY temp_bytes DESC;

-- 查看当前活跃临时文件
SELECT 
    pid,
    usename,
    datname,
    query,
    temp_files,
    sys_size_pretty(temp_bytes) AS temp_size
FROM sys_stat_activity
WHERE temp_files > 0;

-- 查看数据库总体大小
SELECT datname, sys_size_pretty(sys_database_size(datname)) AS size
FROM sys_database WHERE datallowconn ORDER BY sys_database_size(datname) DESC;
```

---

## 三、标准化轻量变更能力

> 本章节提供可控轻量变更操作，遵循「可回滚、可留痕、无高危、轻量化」原则。

### 3.1 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `sys_stat_activity` | 实例正常运行 |
| 活跃临时文件 | `sys_stat_activity` | 无大规模排序/哈希在进行中 |
| 备份 | 确认备份 | 24h内有备份 |
| 磁盘空间 | OS检查 | 使用率 > 80% 才建议清理 |

### 3.2 VACUUM执行（表膨胀清理）

```sql
-- 查看表膨胀情况（死行比例高的表）
SELECT 
    schemaname,
    relname,
    n_live_tup,
    n_dead_tup,
    ROUND(n_dead_tup::numeric / NULLIF(n_live_tup + n_dead_tup, 0) * 100, 2) AS dead_pct,
    last_vacuum,
    last_autovacuum,
    last_analyze,
    last_autoanalyze
FROM sys_stat_user_tables
WHERE n_dead_tup > 1000
ORDER BY n_dead_tup DESC LIMIT 20;

-- 对膨胀严重的表执行VACUUM（不阻塞读写）
VACUUM ANALYZE schema_name.table_name;

-- 如需回收磁盘空间，执行VACUUM FULL（会短暂锁表）
-- VACUUM FULL schema_name.table_name;
-- 注意：VACUUM FULL会锁表，需在维护窗口执行
```

**回滚**: VACUUM操作不可回滚，但VACUUM（非FULL）不阻塞读写，风险可控；VACUUM FULL需在维护窗口执行。

### 3.3 日志文件清理（OS层）

```sql
-- 先确认日志目录实际位置（Kingbase默认为sys_log，可通过log_directory配置）
SHOW log_directory;
SHOW log_destination;
```

```bash
# 查看Kingbase日志目录大小（默认sys_log目录，如配置了log_directory请以实际为准）
ls -lh $KINGBASE_DATA/sys_log/
du -sh $KINGBASE_DATA/sys_log/

# 查看Kingbase运行日志（csvlog格式）
ls -lht $KINGBASE_DATA/sys_log/*.csv | head -20

# 安全清理：删除超过保留期的日志文件（以7天为例）
find $KINGBASE_DATA/sys_log/ -name "*.csv" -mtime +7 -type f -ls

# 仅列出不删除，人工确认后执行
# find $KINGBASE_DATA/sys_log/ -name "*.csv" -mtime +7 -type f -delete

# 清理超过保留期的log格式日志
find $KINGBASE_DATA/sys_log/ -name "kingbase-*.log" -mtime +7 -type f -ls
```

### 3.4 临时文件目录清理（OS层）

```bash
# 查看临时目录配置
SHOW temp_file_limit;
SHOW work_mem;

# 查看临时表空间
SELECT spcname, sys_size_pretty(sys_tablespace_size(oid)) AS size
FROM sys_tablespace WHERE spcname = 'sys_global';

# 查看sys_tmp目录占用（如存在）
du -sh $KINGBASE_DATA/sys_tmp/ 2>/dev/null || echo "目录不存在"

# 清理遗留的临时文件（谨慎执行）
find $KINGBASE_DATA/sys_tmp/ -type f -mtime +1 -ls 2>/dev/null

# 仅列出不删除，人工确认后执行
```

### 3.5 VACUUM日志管理与autovacuum调优评估

```sql
-- 查看autovacuum配置
SHOW autovacuum;
SHOW autovacuum_max_workers;
SHOW autovacuum_naptime;
SHOW autovacuum_vacuum_threshold;
SHOW autovacuum_vacuum_scale_factor;

-- 评估autovacuum是否及时清理死行
SELECT 
    relname,
    n_dead_tup,
    n_live_tup,
    ROUND(n_dead_tup::numeric / NULLIF(n_live_tup, 0) * 100, 2) AS dead_ratio_pct,
    autovacuum_count,
    last_autovacuum
FROM sys_stat_user_tables
WHERE n_dead_tup > 1000
  AND (last_autovacuum IS NULL OR last_autovacuum < now() - interval '1 day')
ORDER BY n_dead_tup DESC LIMIT 10;

-- 如需调整autovacuum参数，建议由DBA评估后执行
-- ALTER SYSTEM SET autovacuum_vacuum_scale_factor = 0.1;
-- SELECT sys_reload_conf();
```

### 3.6 变更后验证

```sql
-- 验证VACUUM效果
SELECT 
    relname, n_live_tup, n_dead_tup,
    sys_size_pretty(sys_total_relation_size(relid)) AS total_size
FROM sys_stat_user_tables
WHERE schemaname = 'public'
ORDER BY sys_total_relation_size(relid) DESC LIMIT 10;

-- 验证临时文件减少
SELECT datname, temp_files, sys_size_pretty(temp_bytes) AS temp_size
FROM sys_stat_database WHERE temp_files > 0;

-- 验证磁盘空间
-- df -h
```

---

## 四、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-clean-temp-log:
- "清理日志" / "日志清理" / "磁盘空间不足"
- "临时文件" / "清理临时表" / "VACUUM"
- "表膨胀" / "死行清理" / "日志归档"
- "autovacuum" / "空间回收"
```
