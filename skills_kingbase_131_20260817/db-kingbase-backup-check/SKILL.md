---
name: "db-kingbase-backup-check"
description: "Kingbase备份状态查询与恢复方案检查技能。核心能力：查询备份文件列表与大小、sys_dump/sys_basebackup备份校验、PITR时间点恢复可行性评估、备份策略适用性分析。适用场景：备份文件完整性校验、恢复方案评估、备份策略查询。禁用场景：不执行实际备份操作、不执行实际恢复操作。"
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
  - name: "backup_path"
    type: "string"
    required: false
    default: ""
    desc: "备份文件路径（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# db-kingbase-backup-check

## 一、推理框架

```text
[用户请求]
    |
    +-- 查询备份文件列表? --> 评估 backup_path 并提供文件查询方案
    +-- 备份完整性校验? --> 提供 sys_dump / sys_basebackup 校验SQL与命令
    +-- PITR恢复可行性评估? --> 查询 WAL归档与基础备份时间线
    +-- 备份策略适用性分析? --> 评估 sys_stat_archiver + 参数配置
    +-- 查询归档状态? --> 执行 sys_stat_archiver
    +-- WAL归档策略调整? --> 进入"标准化轻量变更能力"
    +-- 备份保留周期配置? --> 进入"标准化轻量变更能力"
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- 备份状态查询区分逻辑备份（sys_dump）与物理备份（sys_basebackup）
- PITR可行性评估依赖WAL归档完整性与基础备份时间线匹配
- 任何变更请求（归档策略、保留周期）必须执行检查清单
- 本技能不执行实际备份或恢复命令，仅提供查询与评估

## 二、标准化轻量变更能力

> ⚠️ **变更护栏（强制，任何变更须满足）**：
> - **可追溯**：变更前必须通过 2.1 检查清单记录原值（如 SHOW 当前参数、sys_current_wal_lsn），并留存变更快照，做到有据可查。
> - **可回滚**：每次变更均配套 2.3 回滚方案，回滚使用 `ALTER SYSTEM SET <参数> = '<原值>'; SELECT sys_reload_conf();`，严禁无回滚的变更。
> - **维护窗口低峰期**：仅在生产低峰期（活跃连接数低、无大事务）执行，变更前确认 sys_stat_activity 活跃连接数，必要时经 DBA 二次确认。
> - archive_command / wal_keep_size 等为 reload 生效参数，可自动执行；涉及 archive_mode 等需重启的参数仅记录配置，由人工确认重启，绝不自动重启实例。

### 2.1 变更前检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 当前归档配置 | SHOW archive_mode; SHOW archive_command; | 记录当前值 |
| 归档进程状态 | SELECT * FROM sys_stat_archiver; | 归档正常运行，失败次数为0 |
| 当前WAL位置 | SELECT sys_current_wal_lsn(); | 记录当前LSN |
| 备份路径可用性 | 操作系统命令（ls/du backup_path） | 路径可访问，空间充足 |
| 业务低峰期确认 | SELECT count(*) FROM sys_stat_activity WHERE state='active'; | 活跃连接数低 |

### 2.2 允许的轻量变更操作

**变更1：WAL归档策略调整**
```sql
-- 调整归档命令（需reload生效）
ALTER SYSTEM SET archive_command = 'cp %p /backup/wal/%f';
SELECT sys_reload_conf();

-- 注意：archive_mode从off改为on需重启实例
-- ALTER SYSTEM SET archive_mode = 'on'; -- 需重启，仅记录配置变更
```

**变更2：备份保留周期配置**
```sql
-- 配置WAL保留策略（基于复制槽或wal_keep_size）
ALTER SYSTEM SET wal_keep_size = '1GB';
SELECT sys_reload_conf();

-- 查询复制槽保留策略（若使用slot）
SELECT slot_name, active, restart_lsn,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) as wal_keep_bytes
FROM sys_replication_slots;
```

### 2.3 回滚方案

**回滚1：WAL归档策略回滚**
```sql
-- 恢复归档命令配置
ALTER SYSTEM SET archive_command = '<原值>';
SELECT sys_reload_conf();
```

**回滚2：备份保留周期回滚**
```sql
-- 恢复WAL保留策略
ALTER SYSTEM SET wal_keep_size = '<原值>';
SELECT sys_reload_conf();
```

### 2.4 变更后验证

| 验证项 | 验证SQL | 预期结果 |
|--------|--------|---------|
| 参数是否生效 | SHOW archive_command; SHOW wal_keep_size; | 显示新值 |
| 配置重载状态 | SELECT sys_reload_conf(); | 返回true |
| 归档进程状态 | SELECT * FROM sys_stat_archiver; | last_archived_time正常更新 |
| WAL保留情况 | SELECT * FROM sys_replication_slots; / SHOW wal_keep_size; | 保留策略生效 |

## 三、查询/操作SQL章节

### 3.1 归档状态查询

```sql
-- 查询归档进程状态
SELECT archived_count, last_archived_wal, last_archived_time,
       failed_count, last_failed_wal, last_failed_time,
       stats_reset
FROM sys_stat_archiver;

-- 查询归档配置
SHOW archive_mode;
SHOW archive_command;
SHOW archive_timeout;

-- 查询WAL保留策略
SHOW wal_keep_size;
SHOW max_slot_wal_keep_size;
```

### 3.2 当前WAL与恢复状态查询

```sql
-- 查询当前WAL位置
SELECT sys_current_wal_lsn(), sys_walfile_name(sys_current_wal_lsn());

-- 查询当前是否为恢复模式（备库true）
SELECT sys_is_in_recovery();

-- 查询备库最后回放时间戳
SELECT sys_last_xact_replay_timestamp();

-- 查询WAL切换频率（估算）
SELECT sys_walfile_name(sys_current_wal_lsn()) as current_wal_file,
       sys_current_wal_lsn() as current_lsn;
```

### 3.3 备份文件校验查询（逻辑备份）

```sql
-- 逻辑备份（sys_dump）校验：通过连接验证备份可恢复性
-- 查询目标数据库基本信息
SELECT current_database() as db_name,
       sys_database_size(current_database()) as db_size_bytes,
       sys_size_pretty(sys_database_size(current_database())) as db_size_pretty;

-- 查询表结构完整性（可作为恢复后校验参考）
SELECT schemaname, count(*) as table_count,
       sum(n_live_tup) as total_live_tuples
FROM sys_stat_user_tables
GROUP BY schemaname
ORDER BY table_count DESC;

-- 查询关键表数据量（用于备份前后对比）
SELECT schemaname, relname, n_live_tup,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) as size
FROM sys_stat_user_tables
ORDER BY sys_total_relation_size(schemaname || '.' || relname) DESC
LIMIT 20;
```

### 3.4 物理备份（sys_basebackup）状态评估

```sql
-- 查询复制槽状态（sys_basebackup通常使用临时或持久复制槽）
SELECT slot_name, plugin, slot_type, database,
       active, restart_lsn, confirmed_flush_lsn
FROM sys_replication_slots
WHERE slot_type = 'physical';

-- 查询WAL发送进程状态（物理备份期间）
SELECT pid, usename, application_name, client_addr,
       state, sent_lsn, write_lsn, flush_lsn, replay_lsn
FROM sys_stat_replication
WHERE application_name LIKE '%basebackup%' OR application_name LIKE '%walreceiver%';

-- 查询当前数据库时间线（用于PITR评估）
-- Kingbase/PostgreSQL时间线信息通常存储在sys_control中，需通过sys_controldata命令获取
-- 此处提供LSN与时间戳基线
SELECT sys_current_wal_lsn() as current_lsn,
       current_timestamp as current_time;
```

### 3.5 PITR恢复可行性评估

```sql
-- PITR前提条件检查1：归档模式是否开启
SHOW archive_mode;

-- PITR前提条件检查2：归档命令是否配置
SHOW archive_command;

-- PITR前提条件检查3：归档是否正常工作
SELECT archived_count, failed_count, last_archived_time
FROM sys_stat_archiver;

-- PITR前提条件检查4：WAL文件连续性评估
-- 查询当前WAL文件名与LSN，用于评估归档目录WAL连续性
SELECT sys_current_wal_lsn(),
       sys_walfile_name(sys_current_wal_lsn()) as current_wal_file,
       sys_walfile_name_offset(sys_current_wal_lsn()) as file_offset;

-- 查询恢复目标时间戳可行性（备库回放时间戳参考）
SELECT sys_last_xact_replay_timestamp() as last_replay_time,
       current_timestamp - sys_last_xact_replay_timestamp() as replay_delay
WHERE sys_is_in_recovery();
```

### 3.6 备份策略适用性分析

```sql
-- 查询数据库大小（评估全量备份窗口）
SELECT datname,
       sys_database_size(datname) as size_bytes,
       sys_size_pretty(sys_database_size(datname)) as size_pretty
FROM sys_database
WHERE datallowconn = true
ORDER BY sys_database_size(datname) DESC;

-- 查询WAL生成量估算（基于sys_stat_database累计IO）
SELECT sum(blks_read + blks_hit) as total_blocks,
       sum(xact_commit + xact_rollback) as total_xacts
FROM sys_stat_database
WHERE datname IS NOT NULL;

-- 查询表变更频率（评估增量/WAL备份需求）
SELECT schemaname, relname,
       n_tup_ins + n_tup_upd + n_tup_del as total_changes,
       n_live_tup, n_dead_tup,
       last_vacuum, last_autovacuum, last_analyze
FROM sys_stat_user_tables
ORDER BY n_tup_ins + n_tup_upd + n_tup_del DESC
LIMIT 20;
```

## 六、推理总结

本技能聚焦Kingbase备份状态查询与恢复方案检查。核心覆盖维度：
- 归档状态：sys_stat_archiver提供归档成功率与最后归档时间
- WAL位置：sys_current_wal_lsn() / sys_walfile_name() 提供当前日志基线
- 恢复模式：sys_is_in_recovery() / sys_last_xact_replay_timestamp() 提供备库状态
- 逻辑备份校验：通过数据库对象统计与大小评估备份完整性
- 物理备份评估：复制槽与WAL发送进程状态
- PITR可行性：archive_mode + archive_command + 归档连续性 + 时间戳匹配

变更能力严格限制为：
1. WAL归档策略调整（archive_command配置变更，reload生效）
2. 备份保留周期配置（wal_keep_size、复制槽保留策略）

禁止执行实际备份命令（sys_dump、sys_basebackup）、恢复命令（sys_restore、PITR恢复）以及直接操作备份文件。
