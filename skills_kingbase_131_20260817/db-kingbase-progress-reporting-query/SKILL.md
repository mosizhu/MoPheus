---
name: "db-kingbase-progress-reporting-query"
description: "Kingbase长任务进度监控技能。核心能力：通过sys_stat_progress_*视图查询VACUUM/CLUSTER/CREATE INDEX/COPY等长任务的实时进度与剩余估算。适用场景：大表维护进度观测、CREATE INDEX CONCURRENTLY进度、VACUUM FULL卡顿排查。禁用场景：不终止任务、不修改参数、不执行维护命令。"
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
  - name: "op_type"
    type: "string"
    required: false
    default: "all"
    desc: "任务类型：vacuum/cluster/index/copy/basebackup/all"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# db-kingbase-progress-reporting-query

## 一、推理框架

```text
[用户请求]
    |
    +-- 查看VACUUM进度? --> 执行 sys_stat_progress_vacuum
    +-- 查看CREATE INDEX进度? --> 执行 sys_stat_progress_create_index
    +-- 查看CLUSTER进度? --> 执行 sys_stat_progress_cluster
    +-- 查看COPY进度? --> 执行 sys_stat_progress_copy
    +-- 查看基础备份进度? --> 执行 sys_stat_progress_basebackup
    +-- 汇总所有长任务? --> 执行 UNION ALL 多视图
    +-- 终止/加速任务? --> 超出范围，仅输出进度
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- Kingbase V8R6+/V9 提供 sys_stat_progress_* 系列视图，按 pid 关联 sys_stat_activity
- 长任务（大表 VACUUM FULL / CREATE INDEX CONCURRENTLY / 大批量 COPY）进度可实时观测，避免盲目等待
- 本技能仅做进度查询与剩余估算，不终止任务、不修改参数、不执行维护命令

## 二、查询/操作SQL章节

### 2.1 汇总所有进行中的长任务

```sql
-- 汇总当前所有长任务进度（视图不存在时报错，按需裁剪）
SELECT 'vacuum' AS op, relid::regclass AS target, phase,
       heap_blks_total AS total, heap_blks_scanned AS done, NULL AS extra
FROM sys_stat_progress_vacuum
WHERE EXISTS (SELECT 1 FROM sys_stat_progress_vacuum)
UNION ALL
SELECT 'cluster', relid::regclass, phase,
       heap_blks_total, heap_blks_scanned, NULL
FROM sys_stat_progress_cluster
WHERE EXISTS (SELECT 1 FROM sys_stat_progress_cluster)
UNION ALL
SELECT 'create_index', relid::regclass, phase,
       blocks_total, blocks_done, tuples_total
FROM sys_stat_progress_create_index
WHERE EXISTS (SELECT 1 FROM sys_stat_progress_create_index)
UNION ALL
SELECT 'copy', relid::regclass, command,
       NULL, NULL, bytes_processed
FROM sys_stat_progress_copy
WHERE EXISTS (SELECT 1 FROM sys_stat_progress_copy);
```

### 2.2 VACUUM / VACUUM FULL 进度

```sql
SELECT a.pid, a.usename, a.datname, v.relid::regclass AS relname,
       v.phase,
       v.heap_blks_total, v.heap_blks_scanned, v.heap_blks_vacuumed,
       round(v.heap_blks_scanned::numeric / nullif(v.heap_blks_total, 0) * 100, 2) AS scan_pct,
       round(v.heap_blks_vacuumed::numeric / nullif(v.heap_blks_total, 0) * 100, 2) AS vacuum_pct,
       now() - a.query_start AS elapsed
FROM sys_stat_progress_vacuum v
JOIN sys_stat_activity a ON a.pid = v.pid;
```

### 2.3 CREATE INDEX / REINDEX 进度

```sql
SELECT a.pid, a.usename, a.datname, i.relid::regclass AS relname,
       i.command, i.phase,
       i.blocks_total, i.blocks_done,
       round(i.blocks_done::numeric / nullif(i.blocks_total, 0) * 100, 2) AS block_pct,
       i.tuples_total, i.tuples_done,
       round(i.tuples_done::numeric / nullif(i.tuples_total, 0) * 100, 2) AS tuple_pct,
       now() - a.query_start AS elapsed
FROM sys_stat_progress_create_index i
JOIN sys_stat_activity a ON a.pid = i.pid;
```

### 2.4 CLUSTER / COPY / 基础备份进度

```sql
-- CLUSTER / VACUUM FULL（部分版本归入 cluster 视图）
SELECT a.pid, c.relid::regclass AS relname, c.command, c.phase,
       c.heap_blks_total, c.heap_blks_scanned,
       round(c.heap_blks_scanned::numeric / nullif(c.heap_blks_total, 0) * 100, 2) AS scan_pct
FROM sys_stat_progress_cluster c
JOIN sys_stat_activity a ON a.pid = c.pid;

-- 大批量 COPY 进度
SELECT a.pid, a.datname, cp.relid::regclass AS relname, cp.command, cp.type,
       cp.bytes_processed, cp.bytes_total,
       round(cp.bytes_processed::numeric / nullif(cp.bytes_total, 0) * 100, 2) AS pct
FROM sys_stat_progress_copy cp
JOIN sys_stat_activity a ON a.pid = cp.pid;

-- sys_basebackup 进度（备库搭建/备份期间）
SELECT a.pid, b.phase, b.blocks_total, b.blocks_streamed,
       round(b.blocks_streamed::numeric / nullif(b.blocks_total, 0) * 100, 2) AS stream_pct
FROM sys_stat_progress_basebackup b
JOIN sys_stat_activity a ON a.pid = b.pid;
```

## 三、版本兼容性说明（V8R6 vs V9）

| 视图 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_progress_vacuum | 支持 | 支持 | VACUUM 进度 |
| sys_stat_progress_cluster | 部分 | 支持 | CLUSTER / VACUUM FULL |
| sys_stat_progress_create_index | 部分 | 支持 | CREATE INDEX / REINDEX |
| sys_stat_progress_copy | 部分 | 支持 | COPY 进度 |
| sys_stat_progress_basebackup | 部分 | 支持 | sys_basebackup 进度 |

**适配策略**：
- V8R6 早期小版本可能仅支持 sys_stat_progress_vacuum，查询前用 `WHERE EXISTS` 守卫或先确认视图存在
- 各视图列名在两版本基本一致，pid 关联 sys_stat_activity 通用
- 若视图不存在，回退到 sys_stat_activity 查看 query 字段估算（无精确百分比）

## 四、能力边界与关联技能定位

### 本技能定位
Kingbase 长任务进度专项监控技能。负责通过 sys_stat_progress_* 视图实时观测大表维护任务的执行进度，避免盲目等待。

### 与关联技能的边界划分
- 与 autovacuum-status-query：autovacuum 关注自动清理运行态，本技能覆盖全部长任务（含手动 VACUUM FULL / CREATE INDEX）
- 与 online-ddl-plan：online-ddl-plan 规划在线变更，本技能观测其执行进度
- 本技能不终止任务、不修改参数；卡顿排查结论由 DBA 决策

## 五、推理总结

本技能聚焦 Kingbase 长任务进度监控。核心覆盖维度：
- 进度视图：sys_stat_progress_vacuum / cluster / create_index / copy / basebackup
- 关联会话：通过 pid 关联 sys_stat_activity 获取 elapsed 与语句
- 剩余估算：scan_pct / block_pct / tuple_pct / stream_pct

本技能严格为"查询"定位能力：
- 不终止任务、不修改参数、不执行维护命令
- 进度卡顿的根因分析与处置由 DBA 决策
