---
name: "db-kingbase-slow-query-find"
description: "Kingbase慢查询与SQL性能查询技能。核心能力：慢查询日志查询与统计、EXPLAIN执行计划分析、全表扫描检测、索引使用率统计、sys_stat_statements分析。适用场景：慢查询筛查、执行计划分析、索引评估。禁用场景：不执行索引创建。"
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
  - name: "sql_text"
    type: "string"
    required: false
    default: ""
    desc: "待分析的SQL文本（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# db-kingbase-slow-query-find

## 一、推理框架

```text
[用户请求]
    |
    +-- 查询慢SQL列表? --> 执行 sys_stat_statements 排序
    +-- 分析单条SQL执行计划? --> 执行 EXPLAIN (ANALYZE, BUFFERS)
    +-- 全表扫描检测? --> 查询 sys_stat_user_tables seq_scan 统计
    +-- 索引使用率分析? --> 查询 sys_stat_user_indexes
    +-- 慢查询日志配置查询? --> 执行 SHOW log_min_duration_statement
    +-- 慢查询阈值调整? --> 查询当前参数并给出建议
    +-- sys_stat_statements配置? --> 查询当前参数并给出建议
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- 慢查询分析优先使用sys_stat_statements扩展（如已安装）
- 单条SQL性能问题必须执行EXPLAIN获取执行计划
- 全表扫描检测基于seq_scan/seq_tup_read统计
- 本技能对所有参数仅做查询与建议，不执行 ALTER SYSTEM 等变更操作

## 二、参数查询与优化建议

本技能聚焦"查询与诊断"，不执行任何参数变更（如 ALTER SYSTEM SET）。对慢查询日志阈值、sys_stat_statements 配置等，仅查询当前值并给出优化建议，由用户/DBA 在变更窗口自行实施。

### 2.1 慢查询日志参数查询

```sql
-- 查询当前慢查询日志配置
SHOW log_min_duration_statement;
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE 'log_min_duration_statement'
   OR name LIKE 'log_statement%'
   OR name LIKE 'log_duration'
   OR name LIKE 'logging_collector'
ORDER BY name;
```

建议：若未开启慢查询日志，建议设置 `log_min_duration_statement = 1000`（1秒）以捕获慢SQL；需重载/重启生效，请由 DBA 在变更窗口执行；开启后关注日志目录磁盘空间（`df -h $KINGBASE_LOG_DIR`）。

### 2.2 sys_stat_statements 参数查询

```sql
-- 查询 sys_stat_statements 配置
SELECT name, setting, unit
FROM sys_settings
WHERE name LIKE 'sys_stat_statements%'
ORDER BY name;

-- 确认扩展已安装且正常工作
SELECT count(*) FROM sys_stat_statements;
```

建议：
- 若 `sys_stat_statements.max` 偏小导致高频SQL被挤出统计，建议调大（需重启生效），由 DBA 在变更窗口执行。
- 统计重置 `sys_stat_statements_reset()` 会清空历史，执行前请先导出，且需用户明确确认。

## 三、查询/操作SQL章节

### 3.1 慢查询列表查询（sys_stat_statements）

```sql
-- 查询最耗时的SQL（总时间降序）
SELECT queryid, left(query, 150) as query_preview,
       calls, total_exec_time,
       round(mean_exec_time::numeric, 3) as avg_time_ms,
       round(stddev_exec_time::numeric, 3) as stddev_time_ms,
       rows,
       shared_blks_hit, shared_blks_read,
       round(100.0 * shared_blks_hit / nullif(shared_blks_hit + shared_blks_read, 0), 2) as cache_hit_pct
FROM sys_stat_statements
ORDER BY total_exec_time DESC
LIMIT 20;

-- 查询平均耗时最高的SQL
SELECT queryid, left(query, 150) as query_preview,
       calls,
       round(mean_exec_time::numeric, 3) as avg_time_ms,
       round(max_exec_time::numeric, 3) as max_time_ms,
       rows
FROM sys_stat_statements
WHERE calls > 10
ORDER BY mean_exec_time DESC
LIMIT 20;

-- 查询执行次数最多且较慢的SQL
SELECT queryid, left(query, 150) as query_preview,
       calls,
       round(total_exec_time::numeric, 3) as total_time_ms,
       round(mean_exec_time::numeric, 3) as avg_time_ms,
       round((calls * mean_exec_time)::numeric, 3) as weighted_time_ms
FROM sys_stat_statements
WHERE mean_exec_time > 100
ORDER BY calls DESC
LIMIT 20;
```

### 3.2 执行计划分析（EXPLAIN）

```sql
-- 基础执行计划（不实际执行）
EXPLAIN
<用户提供的SQL语句>;

-- 详细执行计划（实际执行并收集统计）
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
<用户提供的SQL语句>;

-- JSON格式执行计划（便于解析）
EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)
<用户提供的SQL语句>;
```

### 3.3 全表扫描检测

```sql
-- 查询全表扫描次数最多的表
SELECT schemaname, relname,
       seq_scan, seq_tup_read,
       idx_scan, idx_tup_fetch,
       round(seq_tup_read::numeric / nullif(seq_scan, 0), 2) as avg_seq_tuples,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) as table_size
FROM sys_stat_user_tables
WHERE seq_scan > 0
ORDER BY seq_tup_read DESC
LIMIT 30;

-- 查询全表扫描频繁且较大的表（优先优化目标）
SELECT schemaname, relname,
       seq_scan, idx_scan,
       round(seq_scan::numeric / nullif(seq_scan + idx_scan, 0) * 100, 2) as seq_scan_pct,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) as table_size
FROM sys_stat_user_tables
WHERE seq_scan > idx_scan
  AND sys_total_relation_size(schemaname || '.' || relname) > 10485760
ORDER BY sys_total_relation_size(schemaname || '.' || relname) DESC
LIMIT 20;
```

### 3.4 索引使用率统计

```sql
-- 查询索引使用统计（含大小）
SELECT schemaname, relname as table_name, indexrelname as index_name,
       idx_scan, idx_tup_read, idx_tup_fetch,
       sys_size_pretty(sys_relation_size(indexrelid)) as index_size
FROM sys_stat_user_indexes
ORDER BY idx_scan DESC
LIMIT 30;

-- 查询从未使用的索引（潜在优化对象）
SELECT schemaname, relname as table_name, indexrelname as index_name,
       sys_size_pretty(sys_relation_size(indexrelid)) as index_size
FROM sys_stat_user_indexes
WHERE idx_scan = 0
  AND schemaname NOT IN ('sys_catalog', 'information_schema')
ORDER BY sys_relation_size(indexrelid) DESC
LIMIT 30;

-- 查询索引与表大小比例
SELECT schemaname, relname as table_name,
       sys_size_pretty(sys_relation_size(relid)) as table_size,
       sys_size_pretty(sum(sys_relation_size(indexrelid))) as total_index_size,
       round(sum(sys_relation_size(indexrelid))::numeric / nullif(sys_relation_size(relid), 0) * 100, 2) as index_table_ratio
FROM sys_stat_user_indexes
GROUP BY schemaname, relname, relid
ORDER BY sum(sys_relation_size(indexrelid)) DESC
LIMIT 20;
```

### 3.5 慢查询日志配置查询

```sql
-- 查询慢查询日志相关参数
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE 'log_min_duration_statement'
   OR name LIKE 'log_statement%'
   OR name LIKE 'log_duration'
   OR name LIKE 'logging_collector'
ORDER BY name;

-- 查询当前慢查询阈值
SHOW log_min_duration_statement;

-- 查询sys_stat_statements相关配置
SELECT name, setting, unit
FROM sys_settings
WHERE name LIKE 'sys_stat_statements%'
ORDER BY name;
```

### 3.6 查询性能基线查询

```sql
-- 查询各数据库查询统计（累计值）
SELECT datname,
       xact_commit, xact_rollback,
       blks_read, blks_hit,
       round(blks_hit::numeric / nullif(blks_read + blks_hit, 0) * 100, 2) as cache_hit_pct,
       tup_returned, tup_fetched, tup_inserted, tup_updated, tup_deleted,
       conflicts, temp_files, temp_bytes,
       round(tup_returned::numeric / nullif(tup_fetched, 0), 2) as returned_fetched_ratio
FROM sys_stat_database
WHERE datname IS NOT NULL
ORDER BY xact_commit DESC;
```

## 四、版本兼容性说明（V8R6 vs V9）

Kingbase V8R6 与 V9 版本在系统视图和函数上存在差异，慢查询分析时请注意：

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_statements 列名 | total_time / mean_time | total_exec_time / mean_exec_time | V9重命名了时间相关列 |
| sys_stat_statements 列名 | stddev_time | stddev_exec_time | V9重命名了标准差列 |
| sys_stat_wal 视图 | 不存在 | 存在 | V9新增WAL统计视图 |
| EXPLAIN 输出格式 | 基础格式 | 增强格式 | V9支持更多FORMAT选项 |

**适配策略**：
- 查询 sys_stat_statements 前先检查版本或列名，避免列不存在报错
- V8R6 使用 total_time / mean_time / stddev_time
- V9 使用 total_exec_time / mean_exec_time / stddev_exec_time
- 慢查询排序与统计需根据版本选择对应的时间列

**版本检测SQL**：
```sql
-- 获取Kingbase版本
SELECT version();

-- 检查sys_stat_statements列名（判断V8R6还是V9风格）
SELECT column_name 
FROM information_schema.columns 
WHERE table_name = 'sys_stat_statements' 
  AND column_name LIKE '%time%'
ORDER BY column_name;
```

## 五、推理总结

本技能聚焦Kingbase慢查询与SQL性能查询。核心覆盖维度：
- 慢查询列表：sys_stat_statements按total_exec_time / mean_exec_time排序
- 执行计划分析：EXPLAIN (ANALYZE, BUFFERS) 提供详细执行路径与IO统计
- 全表扫描检测：sys_stat_user_tables.seq_scan / seq_tup_read识别低效访问
- 索引使用率：sys_stat_user_indexes.idx_scan识别高频/未使用索引
- 性能基线：sys_stat_database提供库级累计统计

本技能严格为查询/诊断定位能力：
- 慢查询日志、sys_stat_statements 等参数仅查询当前值并给出优化建议，不执行 ALTER SYSTEM 等变更。
- sys_stat_statements_reset() 会清空统计，仅在用户明确确认且已导出历史后建议由 DBA 执行。

禁止执行索引创建（CREATE INDEX）、SQL改写、表结构变更、参数变更等操作。
