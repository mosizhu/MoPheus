---
name: "db-kingbase-capacity-status-query"
description: "Kingbase容量与存储空间状态查询技能。核心能力：查询数据库大小、表空间占用、表大小、索引大小、WAL日志大小。适用场景：查询空间使用情况、检测空间增长趋势、表膨胀预警。禁用场景：不执行数据删除、不执行表空间收缩。"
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
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "数据库名称（可选）"
  - name: "schema_name"
    type: "string"
    required: false
    default: "public"
    desc: "Schema名称（默认public）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# db-kingbase-capacity-status-query

## 一、推理框架

```text
[用户请求]
    |
    +-- 查询数据库大小? --> 执行 sys_database_size()
    +-- 查询表空间占用? --> 执行 sys_tablespace_size()
    +-- 查询表/索引大小? --> 执行 sys_relation_size() / sys_total_relation_size()
    +-- 查询WAL日志大小? --> 执行 sys_ls_waldir() / sys_current_wal_lsn()
    +-- 表膨胀检测? --> 执行 sysstattuple扩展或估算
    +-- WAL归档策略调整? --> 查询当前配置 + 提供建议（不执行变更）
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- 容量查询请求按维度（数据库/表空间/表/索引/WAL）路由到对应SQL
- 表膨胀检测优先使用已有扩展，若无则采用估算方式
- 任何变更请求（如WAL归档策略）必须执行变更前检查清单

## 二、查询与配置建议（不执行变更）

### 2.1 变更前检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 当前磁盘剩余空间 | 操作系统命令（df -h） | 剩余空间 > 变更预期增长量 |
| WAL归档当前配置 | SHOW archive_mode; SHOW archive_command; | 记录当前值 |
| 归档状态 | SELECT * FROM sys_stat_archiver; | 归档进程正常运行 |
| 业务低峰期确认 | SELECT count(*) FROM sys_stat_activity WHERE state='active'; | 活跃连接数低 |

### 2.2 允许的轻量变更操作

**变更1：WAL归档策略调整（仅查询与建议，不执行变更）**
```sql
-- 查询当前WAL归档配置（仅查询）
SHOW archive_mode;
SHOW archive_command;
SELECT * FROM sys_stat_archiver;

-- 调整建议（archive_mode为需重启核心参数，禁止本技能自动变更；
--          archive_command如需调整，须由DBA在维护窗口执行并保留原值以便回滚）：
-- ALTER SYSTEM SET archive_command = 'cp %p /backup/wal/%f';
-- SELECT sys_reload_conf();
```

> 护栏说明：archive_mode 为需重启生效的核心参数，本技能绝不自动变更，必须由DBA在变更工单 + 维护窗口（低峰期、可重启）流程中执行；archive_command 若调整须可追溯（记录原值）、可回滚（保留原值）、维护窗口执行。

**变更2：过期WAL清理评估**
```sql
-- 查询WAL保留策略参数
SHOW wal_keep_size;
SHOW max_slot_wal_keep_size;

-- 评估可清理WAL（仅查询，不执行物理删除）
SELECT sys_current_wal_lsn(), sys_walfile_name(sys_current_wal_lsn());
```

### 2.3 回滚说明

本技能不执行任何 ALTER SYSTEM 变更，故无回滚操作。若DBA按本技能建议实施 archive_command 调整，回滚方式为恢复变更前原值（如 `ALTER SYSTEM SET archive_command = '<原值>'; SELECT sys_reload_conf();`），且须在维护窗口执行、保留变更记录；archive_mode 调整须随实例重启一并回退。

### 2.4 配置验证（查询）

| 验证项 | 验证SQL | 预期结果 |
|--------|--------|---------|
| 参数是否生效 | SHOW archive_command; | 显示新值 |
| 归档进程状态 | SELECT * FROM sys_stat_archiver; | last_archived_time正常更新 |
| 配置重载状态 | SELECT sys_reload_conf(); | 返回true |
| 磁盘空间变化 | 操作系统层面确认 | 空间使用符合预期 |

## 三、查询/操作SQL章节

### 3.1 数据库级容量查询

```sql
-- 查询所有数据库大小（含可读格式）
SELECT datname,
       sys_database_size(datname) as size_bytes,
       sys_size_pretty(sys_database_size(datname)) as size_pretty
FROM sys_database
WHERE datallowconn = true
ORDER BY sys_database_size(datname) DESC;

-- 查询指定数据库的详细信息
SELECT current_database() as db_name,
       sys_database_size(current_database()) as size_bytes,
       sys_size_pretty(sys_database_size(current_database())) as size_pretty;
```

### 3.2 表空间级容量查询

```sql
-- 查询表空间总大小与使用率
SELECT spcname,
       sys_tablespace_location(oid) as location,
       sys_tablespace_size(oid) as size_bytes,
       sys_size_pretty(sys_tablespace_size(oid)) as size_pretty
FROM sys_tablespace
ORDER BY sys_tablespace_size(oid) DESC;

-- 查询表空间下的对象分布
SELECT spcname, relname, relkind,
       sys_size_pretty(sys_relation_size(c.oid)) as rel_size
FROM sys_class c
JOIN sys_tablespace t ON c.reltablespace = t.oid
WHERE c.relkind IN ('r', 'i')
ORDER BY sys_relation_size(c.oid) DESC
LIMIT 50;
```

### 3.3 表与索引级容量查询

```sql
-- 查询Schema下所有表的大小（含toast和索引）
SELECT schemaname, relname,
       sys_size_pretty(sys_relation_size(schemaname || '.' || relname)) as table_size,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) as total_size,
       n_live_tup as live_tuples,
       n_dead_tup as dead_tuples,
       round(n_dead_tup::numeric / nullif(n_live_tup + n_dead_tup, 0) * 100, 2) as dead_ratio
FROM sys_stat_user_tables
WHERE schemaname = 'public'
ORDER BY sys_total_relation_size(schemaname || '.' || relname) DESC
LIMIT 50;

-- 查询单个表及其关联对象大小明细
SELECT relname, relkind,
       sys_size_pretty(sys_relation_size(oid)) as size,
       sys_size_pretty(sys_total_relation_size(oid)) as total_size
FROM sys_class
WHERE relname = 'your_table_name'
   OR reltoastrelid IN (SELECT oid FROM sys_class WHERE relname = 'your_table_name')
ORDER BY sys_total_relation_size(oid) DESC;

-- 查询索引大小统计
SELECT schemaname, relname as index_name,
       sys_size_pretty(sys_relation_size(indexrelid)) as index_size,
       idx_scan, idx_tup_read, idx_tup_fetch
FROM sys_stat_user_indexes
WHERE schemaname = 'public'
ORDER BY sys_relation_size(indexrelid) DESC
LIMIT 50;
```

### 3.4 WAL日志容量查询

```sql
-- 查询当前WAL位置与文件名
SELECT sys_current_wal_lsn(), sys_walfile_name(sys_current_wal_lsn());

-- 查询WAL目录统计（若有权限）
-- SELECT * FROM sys_ls_waldir();

-- 查询归档状态
SELECT archived_count, last_archived_wal, last_archived_time,
       failed_count, last_failed_wal, last_failed_time,
       stats_reset
FROM sys_stat_archiver;

-- 查询复制槽占用WAL情况
SELECT slot_name, plugin, slot_type, database,
       active, restart_lsn, confirmed_flush_lsn,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) as wal_lag_bytes
FROM sys_replication_slots;
```

### 3.5 表膨胀检测查询

```sql
-- 估算表膨胀率（基于统计信息）
SELECT schemaname, relname,
       n_live_tup as live_tuples,
       n_dead_tup as dead_tuples,
       round(n_dead_tup::numeric / nullif(n_live_tup, 0) * 100, 2) as dead_ratio_pct,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) as total_size,
       last_vacuum, last_autovacuum, last_analyze, last_autoanalyze
FROM sys_stat_user_tables
WHERE n_dead_tup > 1000
ORDER BY n_dead_tup DESC
LIMIT 30;

-- 查询需要清理的表（dead_ratio > 10% 且表较大）
SELECT schemaname, relname,
       n_live_tup, n_dead_tup,
       round(n_dead_tup::numeric / nullif(n_live_tup, 0) * 100, 2) as dead_ratio_pct,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) as total_size
FROM sys_stat_user_tables
WHERE n_dead_tup > n_live_tup * 0.1
  AND sys_total_relation_size(schemaname || '.' || relname) > 10485760
ORDER BY sys_total_relation_size(schemaname || '.' || relname) DESC
LIMIT 20;
```

### 3.6 容量增长趋势查询

```sql
-- 查询各数据库对象数量与总容量
SELECT schemaname,
       count(*) as table_count,
       sys_size_pretty(sum(sys_total_relation_size(schemaname || '.' || relname))) as schema_total_size
FROM sys_stat_user_tables
GROUP BY schemaname
ORDER BY sum(sys_total_relation_size(schemaname || '.' || relname)) DESC;
```

## 六、推理总结

本技能聚焦Kingbase容量与存储空间状态查询。覆盖维度包括：
- 数据库级：sys_database_size() 提供单库总容量
- 表空间级：sys_tablespace_size() 提供表空间占用
- 表/索引级：sys_relation_size() / sys_total_relation_size() 提供精细到对象的大小
- WAL级：sys_stat_archiver / sys_current_wal_lsn() 提供日志与归档状态
- 膨胀检测：基于sys_stat_user_tables统计信息估算dead tuple比例

本技能仅执行查询与建议，不执行任何WAL归档参数变更（archive_mode为需重启核心参数，禁止自动变更；archive_command如需调整须由DBA在维护窗口执行）。禁止执行任何实际的数据删除、表空间收缩、VACUUM FULL等可能影响数据完整性的操作。
