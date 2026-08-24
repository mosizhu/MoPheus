---
name: "db-kingbase-autovacuum-status-query"
description: "Kingbase自动清理(autovacuum)状态监控技能。核心能力：查询运行中的autovacuum/vacuum任务、VACUUM进度、死元组堆积TOP表、autovacuum关键参数与触发阈值。适用场景：表膨胀预警、autovacuum不及时排查、VACUUM进度观测。禁用场景：不执行VACUUM/ANALYZE、不修改autovacuum参数。"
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
  - name: "db_name"
    type: "string"
    required: false
    default: ""
    desc: "目标数据库名（可选，默认当前库）"
  - name: "schema_name"
    type: "string"
    required: false
    default: "public"
    desc: "Schema名称（默认public）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# db-kingbase-autovacuum-status-query

## 一、推理框架

```text
[用户请求]
    |
    +-- 查看正在运行的autovacuum? --> 执行 sys_stat_activity WHERE backend_type LIKE '%vacuum%'
    +-- 查看VACUUM进度? --> 执行 sys_stat_progress_vacuum
    +-- 死元组堆积TOP表? --> 执行 sys_stat_user_tables 按 n_dead_tup 排序
    +-- 查询autovacuum参数? --> 执行 sys_settings WHERE name LIKE 'autovacuum%'
    +-- 评估触发阈值? --> 结合 autovacuum_vacuum_scale_factor / threshold
    +-- 执行VACUUM/ANALYZE? --> 超出范围，仅输出诊断
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- autovacuum 不及时会导致表膨胀、索引膨胀、统计信息过期，进而影响性能与 XID 回卷风险
- 死元组堆积优先通过 sys_stat_user_tables 的 n_dead_tup / n_live_tup 评估
- 本技能仅做监控与诊断，不执行 VACUUM / ANALYZE，不修改 autovacuum 参数

## 二、查询/操作SQL章节

### 2.1 正在运行的 autovacuum / vacuum 任务

```sql
-- 查询当前 autovacuum worker 及手动 vacuum 会话
SELECT pid, datname, usename, state, backend_type,
       query, query_start,
       now() - query_start AS duration
FROM sys_stat_activity
WHERE backend_type LIKE '%vacuum%'
   OR query LIKE 'autovacuum:%'
   OR query LIKE 'VACUUM%'
ORDER BY query_start;
```

### 2.2 VACUUM 实时进度（V8R6+/V9）

```sql
-- 正在进行的 VACUUM 进度
SELECT relid::regclass AS relname, phase,
       heap_blks_total, heap_blks_scanned, heap_blks_vacuumed,
       index_vacuum_count, max_dead_tuples, dead_tuples
FROM sys_stat_progress_vacuum;

-- 关联会话估算扫描进度百分比
SELECT a.pid, a.usename, a.datname, v.relid::regclass AS relname,
       v.phase,
       v.heap_blks_total, v.heap_blks_scanned, v.heap_blks_vacuumed,
       round(v.heap_blks_scanned::numeric / nullif(v.heap_blks_total, 0) * 100, 2) AS scan_pct
FROM sys_stat_progress_vacuum v
JOIN sys_stat_activity a ON a.pid = v.pid;
```

### 2.3 死元组堆积 TOP 表（表膨胀预警）

```sql
-- 死元组最多的表（优先关注）
SELECT schemaname, relname,
       n_live_tup, n_dead_tup,
       round(n_dead_tup::numeric / nullif(n_live_tup, 0) * 100, 2) AS dead_ratio_pct,
       last_vacuum, last_autovacuum, last_analyze, last_autoanalyze,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS size
FROM sys_stat_user_tables
WHERE n_dead_tup > 1000
ORDER BY n_dead_tup DESC
LIMIT 30;

-- 膨胀率超 20% 且较大的表（优先优化目标）
SELECT schemaname, relname,
       n_live_tup, n_dead_tup,
       round(n_dead_tup::numeric / nullif(n_live_tup, 0) * 100, 2) AS dead_ratio_pct,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS size
FROM sys_stat_user_tables
WHERE n_dead_tup > n_live_tup * 0.2
  AND sys_total_relation_size(schemaname || '.' || relname) > 10485760
ORDER BY sys_total_relation_size(schemaname || '.' || relname) DESC
LIMIT 20;
```

### 2.4 autovacuum 关键参数与触发阈值

```sql
-- 查询 autovacuum 相关参数
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE 'autovacuum%'
   OR name IN ('vacuum_cost_delay', 'vacuum_cost_limit',
               'vacuum_freeze_min_age', 'vacuum_freeze_table_age',
               'old_snapshot_threshold')
ORDER BY name;

-- 评估某表触发 autovacuum 的死元组阈值
-- 触发条件：n_dead_tup >= autovacuum_vacuum_threshold
--                     + autovacuum_vacuum_scale_factor * n_live_tup
SELECT schemaname, relname, n_live_tup, n_dead_tup,
       (SELECT setting::numeric FROM sys_settings WHERE name='autovacuum_vacuum_threshold')
         + (SELECT setting::numeric FROM sys_settings WHERE name='autovacuum_vacuum_scale_factor') * n_live_tup
         AS autovacuum_trigger_threshold,
       CASE WHEN n_dead_tup >=
         (SELECT setting::numeric FROM sys_settings WHERE name='autovacuum_vacuum_threshold')
         + (SELECT setting::numeric FROM sys_settings WHERE name='autovacuum_vacuum_scale_factor') * n_live_tup
       THEN '已触发/即将触发' ELSE '未触发' END AS status
FROM sys_stat_user_tables
WHERE n_dead_tup > 0
ORDER BY n_dead_tup DESC
LIMIT 20;
```

## 三、版本兼容性说明（V8R6 vs V9）

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_progress_vacuum | 支持 | 支持 | VACUUM 进度 |
| sys_stat_user_tables 死元组统计 | 支持 | 支持 | n_dead_tup / n_live_tup |
| autovacuum 参数 | 支持 | 支持 | 基本一致 |
| vacuum_cost_* 流控 | 支持 | 支持 | 控制 vacuum IO 成本 |

**适配策略**：
- sys_stat_progress_vacuum 在 V8R6 部分小版本可能列较少，查询前确认列存在
- autovacuum 参数两版本基本一致，触发阈值公式通用

## 四、能力边界与关联技能定位

### 本技能定位
Kingbase 自动清理(autovacuum)状态专项监控技能。负责 autovacuum 任务、VACUUM 进度、死元组堆积、触发阈值的只读诊断，用于表膨胀预警。

### 与关联技能的边界划分
- 与 table-maintenance：table-maintenance 关注表的维护操作，本技能关注 autovacuum 运行态监控
- 与 stats-refresh：stats-refresh 执行 ANALYZE，本技能仅监控不执行
- 与 xid-wraparound-query：XID 回卷关注冻结年龄，本技能关注死元组与 autovacuum 活跃度，二者互补

## 五、推理总结

本技能聚焦 Kingbase autovacuum 状态监控。核心覆盖维度：
- 运行态：sys_stat_activity 中的 autovacuum worker
- 进度：sys_stat_progress_vacuum 扫描/清理进度
- 堆积：sys_stat_user_tables 死元组 TOP 表
- 阈值：autovacuum_vacuum_scale_factor / threshold 触发评估

本技能严格为"监控/查询"定位能力：
- 不执行 VACUUM / ANALYZE
- 不修改 autovacuum 参数；参数调整由 DBA 在变更窗口执行
