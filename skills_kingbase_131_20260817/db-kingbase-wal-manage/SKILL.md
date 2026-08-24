---
name: "db-kingbase-wal-manage"
description: "Kingbase WAL日志管理技能。核心能力：WAL生成速率监控、WAL文件清理策略、归档策略配置、WAL保留参数调整、WAL诊断与故障处理。适用场景：WAL堆积处理、归档策略调整、WAL保留周期设置、WAL磁盘空间管理。禁用场景：不直接执行WAL文件删除（需DBA评估）。"
version: "v1.0.0"
tags:
  - "db-query"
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
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase WAL日志管理技能

> 负责Kingbase WAL（Write-Ahead Logging）日志的全生命周期管理。包括生成监控、清理策略、归档配置、保留参数调整和故障处理。

---

## 〇、Kingbase配置文件命名说明

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

```sql
SELECT name, setting FROM sys_settings WHERE name = 'data_directory';
```

---

## 一、推理框架：WAL管理决策链

```
WAL管理需求
    |
    v
[步骤1] 监控WAL状态
    | 当前LSN/生成量/堆积量
    v
[步骤2] 判断异常类型
    | 堆积 / 归档失败 / 磁盘满
    v
[步骤3] 制定处理方案
    | 调整保留参数 / 修复归档 / 清理slot
    v
[步骤4] 执行变更
```

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 当前WAL位置 | SELECT sys_current_wal_lsn(); | 记录基线 |
| 归档模式 | SHOW archive_mode; | 记录状态 |
| 归档状态 | SELECT * FROM sys_stat_archiver; | failed_count=0 |
| 复制槽状态 | SELECT * FROM sys_replication_slots; | 无inactive堆积 |
| 磁盘空间 | OS df 命令 | 剩余空间 > 20% |

### 2.2 WAL生成监控

#### 2.2.1 当前WAL状态

```sql
-- 当前WAL位置与文件
SELECT sys_current_wal_lsn() AS current_lsn,
       sys_walfile_name(sys_current_wal_lsn()) AS current_wal_file,
       sys_walfile_name_offset(sys_current_wal_lsn()) AS file_offset;

-- WAL统计（V9+）
SELECT * FROM sys_stat_wal;
```

#### 2.2.2 WAL生成速率（基于sys_stat_database）

```sql
-- 估算WAL生成量（基于xact_commit等指标）
SELECT datname, xact_commit, xact_rollback,
       blks_read, blks_hit, temp_files, temp_bytes
FROM sys_stat_database
WHERE datname NOT IN ('template0', 'template1');
```

#### 2.2.3 检查点统计

```sql
-- 检查点触发情况
SELECT checkpoints_timed, checkpoints_req,
       buffers_checkpoint, buffers_clean, buffers_backend,
       checkpoint_write_time, checkpoint_sync_time
FROM sys_stat_bgwriter;
```

### 2.3 WAL保留参数调整

#### 2.3.1 max_wal_size 调整

```sql
-- 当前值
SHOW max_wal_size;

-- 调整方案（reload生效）
-- ALTER SYSTEM SET max_wal_size = '8GB';
-- SELECT sys_reload_conf();
```

**回滚**：
```sql
-- ALTER SYSTEM SET max_wal_size = '<原值>';
-- SELECT sys_reload_conf();
```

#### 2.3.2 min_wal_size 调整

```sql
-- ALTER SYSTEM SET min_wal_size = '2GB';
-- SELECT sys_reload_conf();
```

#### 2.3.3 wal_keep_size / wal_keep_segments

```sql
-- V9 使用 wal_keep_size
-- V8R6 使用 wal_keep_segments
SHOW wal_keep_size;  -- V9
SHOW wal_keep_segments;  -- V8R6

-- 调整（V9 reload生效，V8R6需重启）
-- ALTER SYSTEM SET wal_keep_size = '2GB';  -- V9
-- SELECT sys_reload_conf();
```

#### 2.3.4 max_slot_wal_keep_size

```sql
-- V9 新参数（控制单个slot的WAL保留上限）
SHOW max_slot_wal_keep_size;
-- ALTER SYSTEM SET max_slot_wal_keep_size = '10GB';
-- SELECT sys_reload_conf();
```

### 2.4 WAL归档配置

#### 2.4.1 归档模式启用

```sql
-- 查看当前
SHOW archive_mode;
SHOW archive_command;

-- 启用归档模式（需重启）
-- ALTER SYSTEM SET archive_mode = 'on';
-- ALTER SYSTEM SET archive_command = 'test ! -f /backup/wal/%f && cp %p /backup/wal/%f';
-- 需重启实例
```

**回滚**：
```sql
-- ALTER SYSTEM SET archive_mode = 'off';
-- 需重启
```

#### 2.4.2 归档命令调整

```sql
-- 本地归档
-- ALTER SYSTEM SET archive_command = 'test ! -f /backup/wal/%f && cp %p /backup/wal/%f';
-- 远程归档（rsync示例）
-- ALTER SYSTEM SET archive_command = 'rsync -a %p backup-server:/backup/wal/%f';
-- SELECT sys_reload_conf();
```

#### 2.4.3 归档超时

```sql
-- archive_timeout 控制WAL切换频率
-- ALTER SYSTEM SET archive_timeout = '60';  -- 60秒
-- SELECT sys_reload_conf();
```

#### 2.4.4 wal_compression 启用

```sql
-- V8R6+ / V9 支持
SHOW wal_compression;
-- ALTER SYSTEM SET wal_compression = on;
-- SELECT sys_reload_conf();
```

### 2.5 变更后验证

```sql
-- 验证参数生效
SELECT name, setting FROM sys_settings
WHERE name IN ('max_wal_size', 'min_wal_size', 'wal_keep_size', 'archive_mode', 'archive_command')
ORDER BY name;

-- 验证归档状态
SELECT archived_count, failed_count, last_archived_time, last_failed_time
FROM sys_stat_archiver;
```

---

## 三、查询/操作SQL章节

### 3.1 WAL堆积诊断

```sql
-- 1. 当前WAL总大小（通过目录）
-- 需OS层执行: du -sh $PGDATA/pg_wal
-- 或在Kingbase中查询:

-- 2. WAL堆积量
SELECT count(*) AS wal_files_count
FROM sys_stat_wal  -- V9
-- 或V8R6通过目录查询
;

-- 3. 复制槽导致的WAL堆积
SELECT slot_name,
       active,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS lag_bytes,
       sys_size_pretty(sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn)) AS lag_pretty
FROM sys_replication_slots
WHERE active = false  -- inactive的slot可能导致WAL堆积
ORDER BY lag_bytes DESC;
```

### 3.2 WAL磁盘空间预警

```sql
-- 数据库总大小 vs 磁盘
SELECT sys_size_pretty(sum(sys_database_size(datname))) AS total_db_size
FROM sys_database WHERE datallowconn = true;

-- 单库WAL估算
SELECT datname,
       sys_size_pretty(sys_database_size(datname)) AS db_size
FROM sys_database WHERE datallowconn = true
ORDER BY sys_database_size(datname) DESC;
```

### 3.3 归档状态全量查询

```sql
-- 归档统计
SELECT archived_count, failed_count,
       last_archived_wal, last_archived_time,
       last_failed_wal, last_failed_time,
       stats_reset
FROM sys_stat_archiver;

-- 归档相关配置
SELECT name, setting FROM sys_settings
WHERE name LIKE 'archive%' OR name LIKE '%wal%'
ORDER BY name;
```

---

## 四、WAL堆积处理流程

### 4.1 复制槽导致的WAL堆积

```sql
-- 步骤1：识别堆积的复制槽
SELECT slot_name, active, restart_lsn,
       sys_size_pretty(sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn)) AS lag_size
FROM sys_replication_slots
WHERE active = false
ORDER BY sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) DESC;

-- 步骤2：评估是否可清理
-- 确认无业务依赖后可删除

-- 步骤3：清理无用的复制槽
-- SELECT sys_drop_replication_slot('slot_name');
```

### 4.2 归档失败导致的WAL堆积

```sql
-- 步骤1：检查归档状态
SELECT * FROM sys_stat_archiver WHERE failed_count > 0;

-- 步骤2：查看归档命令
SHOW archive_command;

-- 步骤3：手动测试归档命令
-- 在OS层执行 archive_command 验证（用真实WAL文件）

-- 步骤4：修复归档命令
-- ALTER SYSTEM SET archive_command = '<新命令>';
-- SELECT sys_reload_conf();

-- 步骤5：手动归档堆积的WAL
-- 需OS层执行 pg_archivecleanup 或手动cp
```

### 4.3 磁盘空间不足处理

```sql
-- 步骤1：检查磁盘
-- OS层: df -h $PGDATA

-- 步骤2：紧急处理方案
-- 方案A: 调小 max_wal_size
-- ALTER SYSTEM SET max_wal_size = '2GB';
-- SELECT sys_reload_conf();

-- 方案B: 强制检查点（释放WAL）
-- CHECKPOINT;  -- 谨慎使用

-- 方案C: 归档成功后回收
-- 需先确保归档配置正确
```

---

## 五、WAL参数推荐

| 参数 | 写密集型 | 读密集型 | 默认 |
|-----|---------|---------|------|
| max_wal_size | 16GB-32GB | 4GB-8GB | 1GB |
| min_wal_size | 4GB | 1GB | 80MB |
| wal_keep_size | 4GB | 1GB | 0 (off) |
| checkpoint_completion_target | 0.9 | 0.9 | 0.5 |
| wal_compression | on | on | off |
| archive_timeout | 300 | 600 | 0 |

---

## 六、版本兼容性说明（V8R6 vs V9）

| 项目 | V8R6 | V9 | 说明 |
|-----|-----|-----|------|
| wal_keep_segments | ✅ | 已弃用 | V9用wal_keep_size |
| wal_keep_size | 部分 | ✅ | V9新参数 |
| max_slot_wal_keep_size | 不支持 | ✅ | V9新参数 |
| sys_stat_wal视图 | 不存在 | ✅ | V9新增 |
| wal_compression | 支持 | 支持 | 增强 |
| 归档模式 | 完整支持 | 完整支持 | 兼容 |

---

## 七、推理总结

本技能聚焦Kingbase WAL日志管理。核心能力：

1. **WAL监控**：生成速率、堆积量、磁盘占用
2. **参数调整**：max_wal_size、wal_keep_size、max_slot_wal_keep_size
3. **归档管理**：archive_mode、archive_command、archive_timeout
4. **故障处理**：堆积清理、归档修复、磁盘回收

**变更能力边界**：
- ✅ 可执行：reload类参数即时调整
- ⚠️ 提供方案：archive_mode切换需重启
- ❌ 不执行：直接删除WAL文件（高危）

> **适用场景**: WAL堆积处理、归档策略调整、磁盘空间管理
