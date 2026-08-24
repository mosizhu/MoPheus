---
name: "db-kingbase-shared-buffer-status-query"
description: "Kingbase共享缓冲区与缓存状态查询技能。核心能力：Shared Buffer命中率与状态查询、WAL配置与使用率、表缓存统计、Checkpoint状态、关键参数基线。适用场景：共享缓冲区状态检查、命中率评估、WAL监控。禁用场景：不修改Buffer Pool大小等核心参数。"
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

# db-kingbase-shared-buffer-status-query

## 一、推理框架

```text
[用户请求]
    |
    +-- 查询Shared Buffer命中率? --> 执行 sys_stat_database 命中率计算
    +-- 查询表级缓存统计? --> 执行 sys_statio_user_tables
    +-- 查询索引缓存统计? --> 执行 sys_statio_user_indexes
    +-- 查询WAL状态? --> 执行 sys_stat_bgwriter / sys_current_wal_lsn
    +-- 查询Checkpoint状态? --> 执行 sys_stat_bgwriter
    +-- WAL参数微调? --> 查询当前参数并给出建议
    +-- Checkpoint参数评估? --> 查询当前参数并给出建议
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- 缓冲区命中率优先查询sys_stat_database库级统计
- 表级/索引级缓存细节通过sys_statio_*视图获取
- WAL与Checkpoint状态通过sys_stat_bgwriter获取
- 本技能对所有参数仅做查询与建议，不执行 ALTER SYSTEM 等变更操作

## 二、参数查询与优化建议

本技能为"状态查询"定位能力，不执行任何参数变更（如 ALTER SYSTEM SET wal_buffers / max_wal_size / checkpoint_*）。对 WAL、Checkpoint、Buffer 等参数仅查询当前值并给出优化建议，由 DBA 在变更窗口自行实施。

### 2.1 WAL 参数查询与建议

```sql
-- 查询当前 WAL / 大小相关配置
SELECT name, setting, unit
FROM sys_settings
WHERE name LIKE 'wal_%'
   OR name LIKE 'max_wal%'
   OR name LIKE 'min_wal%'
ORDER BY name;

-- 查询当前 WAL 位置与归档状态
SELECT sys_current_wal_lsn(), sys_walfile_name(sys_current_wal_lsn());
SELECT archived_count, last_archived_wal, last_archived_time,
       failed_count, last_failed_wal, last_failed_time
FROM sys_stat_archiver;
```

建议：
- wal_buffers / max_wal_size / min_wal_size 调整均需重启生效，建议在变更窗口由 DBA 评估后执行；调整前记录原值。
- 若归档失败频繁（failed_count 增长），优先排查归档命令与磁盘，而非贸然调大 WAL 上限。

### 2.2 Checkpoint 参数查询与建议

```sql
-- 查询 Checkpoint 相关配置
SELECT name, setting, unit
FROM sys_settings
WHERE name IN ('checkpoint_completion_target', 'checkpoint_timeout', 'checkpoint_warning');

-- 查询 Checkpoint 与后台写统计
SELECT checkpoints_timed, checkpoints_req,
       buffers_checkpoint, buffers_clean, buffers_backend
FROM sys_stat_bgwriter;
```

建议：
- 若 checkpoints_req 占比偏高（频繁被动 Checkpoint），可适当调大 max_wal_size 或提高 checkpoint_completion_target（reload 生效）；属变更操作，由 DBA 在变更窗口执行。
- shared_buffers、effective_cache_size 等核心内存参数仅查询，修改需重启且影响重大，须走变更工单。


## 三、查询/操作SQL章节

### 3.1 Shared Buffer命中率查询

```sql
-- 数据库级Buffer命中率
SELECT datname,
       blks_hit, blks_read,
       round(blks_hit::numeric / nullif(blks_hit + blks_read, 0) * 100, 2) as cache_hit_pct
FROM sys_stat_database
WHERE datname IS NOT NULL
ORDER BY cache_hit_pct;

-- 当前数据库实时命中率
SELECT current_database() as db_name,
       blks_hit, blks_read,
       round(blks_hit::numeric / nullif(blks_hit + blks_read, 0) * 100, 2) as cache_hit_pct
FROM sys_stat_database
WHERE datname = current_database();

-- 查询共享缓冲区配置
SHOW shared_buffers;
SHOW effective_cache_size;
```

### 3.2 表级缓存统计（sys_statio_user_tables）

```sql
-- 查询表级Buffer命中情况
SELECT schemaname, relname,
       heap_blks_read, heap_blks_hit,
       round(heap_blks_hit::numeric / nullif(heap_blks_hit + heap_blks_read, 0) * 100, 2) as heap_hit_pct,
       idx_blks_read, idx_blks_hit,
       round(idx_blks_hit::numeric / nullif(idx_blks_hit + idx_blks_read, 0) * 100, 2) as idx_hit_pct,
       toast_blks_read, toast_blks_hit,
       tidx_blks_read, tidx_blks_hit
FROM sys_statio_user_tables
WHERE heap_blks_hit + heap_blks_read > 0
ORDER BY heap_blks_hit + heap_blks_read DESC
LIMIT 30;

-- 查询Buffer命中率较低的表（高IO表）
SELECT schemaname, relname,
       heap_blks_read, heap_blks_hit,
       round(heap_blks_hit::numeric / nullif(heap_blks_hit + heap_blks_read, 0) * 100, 2) as heap_hit_pct
FROM sys_statio_user_tables
WHERE heap_blks_hit + heap_blks_read > 1000
  AND round(heap_blks_hit::numeric / nullif(heap_blks_hit + heap_blks_read, 0) * 100, 2) < 95
ORDER BY heap_blks_read DESC
LIMIT 20;
```

### 3.3 索引级缓存统计（sys_statio_user_indexes）

```sql
-- 查询索引Buffer命中情况
SELECT schemaname, relname as table_name, indexrelname as index_name,
       idx_blks_read, idx_blks_hit,
       round(idx_blks_hit::numeric / nullif(idx_blks_hit + idx_blks_read, 0) * 100, 2) as idx_hit_pct
FROM sys_statio_user_indexes
WHERE idx_blks_hit + idx_blks_read > 0
ORDER BY idx_blks_hit + idx_blks_read DESC
LIMIT 30;

-- 查询索引命中率较低的对象
SELECT schemaname, relname as table_name, indexrelname as index_name,
       idx_blks_read, idx_blks_hit,
       round(idx_blks_hit::numeric / nullif(idx_blks_hit + idx_blks_read, 0) * 100, 2) as idx_hit_pct
FROM sys_statio_user_indexes
WHERE idx_blks_hit + idx_blks_read > 1000
  AND round(idx_blks_hit::numeric / nullif(idx_blks_hit + idx_blks_read, 0) * 100, 2) < 98
ORDER BY idx_blks_read DESC
LIMIT 20;
```

### 3.4 WAL配置与状态查询

```sql
-- 查询WAL相关配置
SELECT name, setting, unit
FROM sys_settings
WHERE name LIKE 'wal_%'
   OR name LIKE 'max_wal%'
   OR name LIKE 'min_wal%'
ORDER BY name;

-- 查询当前WAL位置
SELECT sys_current_wal_lsn(), sys_walfile_name(sys_current_wal_lsn());

-- 查询WAL发送/接收LSN（主从环境）
SELECT client_addr, state, sent_lsn, write_lsn, flush_lsn, replay_lsn
FROM sys_stat_replication;

-- 查询归档状态
SELECT archived_count, last_archived_wal, last_archived_time,
       failed_count, last_failed_wal, last_failed_time
FROM sys_stat_archiver;
```

### 3.5 Checkpoint与后台写统计（sys_stat_bgwriter）

```sql
-- 查询Checkpoint与后台写统计
SELECT checkpoints_timed, checkpoints_req,
       round(checkpoints_req::numeric / nullif(checkpoints_timed + checkpoints_req, 0) * 100, 2) as checkpoint_req_pct,
       buffers_checkpoint, buffers_clean, buffers_backend,
       round(buffers_checkpoint::numeric / nullif(buffers_checkpoint + buffers_clean + buffers_backend, 0) * 100, 2) as checkpoint_buffers_pct,
       maxwritten_clean, buffers_backend_fsync,
       round(buffers_backend::numeric / nullif(buffers_checkpoint + buffers_clean + buffers_backend, 0) * 100, 2) as backend_buffers_pct,
       buffers_alloc, stats_reset
FROM sys_stat_bgwriter;

-- 分析Checkpoint频率（若stats_reset已知）
SELECT checkpoints_timed, checkpoints_req,
       current_timestamp - stats_reset as stats_duration,
       round((checkpoints_timed + checkpoints_req)::numeric / extract(epoch from (current_timestamp - stats_reset)) * 3600, 2) as checkpoints_per_hour
FROM sys_stat_bgwriter;
```

### 3.6 关键参数基线查询

```sql
-- 查询缓冲区与性能相关核心参数
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name IN (
  'shared_buffers', 'effective_cache_size', 'work_mem',
  'maintenance_work_mem', 'wal_buffers', 'max_wal_size',
  'min_wal_size', 'checkpoint_completion_target', 'checkpoint_timeout',
  'random_page_cost', 'seq_page_cost', 'effective_io_concurrency'
)
ORDER BY name;

-- 查询自动清理相关参数
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE 'autovacuum%'
ORDER BY name;
```

## 六、推理总结

本技能聚焦Kingbase共享缓冲区与缓存状态查询。核心覆盖维度：
- 库级命中率：sys_stat_database.blks_hit / (blks_hit + blks_read)
- 表级缓存：sys_statio_user_tables.heap_blks_hit / heap_blks_read
- 索引级缓存：sys_statio_user_indexes.idx_blks_hit / idx_blks_read
- WAL状态：sys_current_wal_lsn() / sys_stat_archiver
- Checkpoint统计：sys_stat_bgwriter.checkpoints_timed / checkpoints_req

本技能严格为"状态查询"定位能力：
- WAL、Checkpoint、Buffer 等参数仅查询当前值并给出优化建议，不执行 ALTER SYSTEM 等变更。
- shared_buffers、effective_cache_size 等核心内存参数仅查询，修改需重启且影响重大，须走变更工单。

禁止执行实例重启、参数变更等操作。
