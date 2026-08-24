---
name: "db-kingbase-perf-deepdive"
description: "Kingbase性能深度分析技能。通过sys_stat_statements、等待事件、Buffer Cache、锁争用、WAL等多维度深度性能分析，定位性能瓶颈根因。适用场景：性能瓶颈深度定位；慢查询根因分析；系统级性能调优前置分析。禁用场景：不修改任何配置参数；不终止会话；不触发告警"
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
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 性能深度分析

## 核心能力

通过sys_stat_statements TOP SQL分析、等待事件深度诊断、Buffer Cache命中率分析、锁争用诊断、WAL生成与刷盘分析、临时文件与排序内存分析等多维度深度性能分析，定位性能瓶颈根因。

## 适用场景

- 性能瓶颈深度定位
- 慢查询根因分析
- 系统级性能调优前置分析
- 容量规划性能基线采集

## 禁用场景

- 不修改任何配置参数
- 不终止会话
- 不触发告警
- 仅只读采集与分析

## 深度分析查询参考

### 1. TOP SQL深度分析

```sql
-- 按总耗时排序TOP 20
SELECT queryid,
       calls,
       round(total_exec_time::numeric, 2) as total_ms,
       round(mean_exec_time::numeric, 2) as avg_ms,
       round(max_exec_time::numeric, 2) as max_ms,
       round(total_exec_time::numeric / sum(total_exec_time) OVER () * 100, 2) as pct_total,
       rows,
       shared_blks_hit,
       shared_blks_read,
       round(shared_blks_hit::numeric / NULLIF(shared_blks_hit + shared_blks_read, 0) * 100, 2) as hit_ratio
FROM sys_stat_statements
ORDER BY total_exec_time DESC
LIMIT 20;

-- 按平均耗时排序（排除低频查询）
SELECT queryid, calls, round(mean_exec_time::numeric, 2) as avg_ms,
       round(total_exec_time::numeric, 2) as total_ms
FROM sys_stat_statements
WHERE calls > 10
ORDER BY mean_exec_time DESC
LIMIT 20;
```

### 2. 等待事件深度分析

```sql
-- 等待事件分布
SELECT event_type, event, count(*) as waiters,
       round(avg(wait_time)::numeric, 2) as avg_wait_ms
FROM sys_stat_activity
WHERE wait_event IS NOT NULL
GROUP BY event_type, event
ORDER BY count(*) DESC;

-- 历史等待事件统计
SELECT event_type, event,
       calls as wait_count,
       round(total_wait_time::numeric, 2) as total_ms
FROM sys_stat_wait_events
ORDER BY total_wait_time DESC
LIMIT 20;
```

### 3. Buffer Cache深度分析

```sql
-- 数据库级缓存命中率
SELECT datname,
       blks_hit, blks_read,
       round(blks_hit::numeric / NULLIF(blks_hit + blks_read, 0) * 100, 2) as hit_ratio
FROM sys_stat_database
WHERE datname NOT LIKE 'template%';

-- 表级缓存命中率
SELECT relname,
       heap_blks_read, heap_blks_hit,
       round(heap_blks_hit::numeric / NULLIF(heap_blks_hit + heap_blks_read, 0) * 100, 2) as hit_ratio
FROM sys_statio_user_tables
ORDER BY heap_blks_read DESC
LIMIT 20;
```

### 4. WAL生成与刷盘分析

```sql
-- WAL生成统计
SELECT * FROM sys_stat_wal;

-- WAL文件数量与大小
SELECT count(*) as wal_count,
       round(sum(size)::numeric / 1024 / 1024, 2) as total_mb
FROM pg_ls_waldir();

-- 检查点统计
SELECT * FROM sys_stat_bgwriter;
```

### 5. 锁争用深度分析

```sql
-- 锁等待链
SELECT blocked.pid as blocked_pid,
       blocked.query as blocked_query,
       blocking.pid as blocking_pid,
       blocking.query as blocking_query,
       blocked.mode as blocked_mode,
       blocking.mode as blocking_mode
FROM sys_stat_activity blocked
JOIN sys_stat_activity blocking ON blocking.pid = ANY(sys_blocking_pids(blocked.pid))
WHERE blocked.wait_event_type = 'Lock';

-- 长事务检测
SELECT pid, now() - xact_start as duration, query, state
FROM sys_stat_activity
WHERE xact_start IS NOT NULL
  AND now() - xact_start > interval '5 minutes'
ORDER BY duration DESC;
```

### 6. 临时文件与内存分析

```sql
-- 临时文件使用
SELECT datname, temp_files, temp_bytes,
       round(temp_bytes::numeric / 1024 / 1024, 2) as temp_mb
FROM sys_stat_database
WHERE temp_files > 0;

-- 排序内存使用
SELECT datname, sorts, sort_spills
FROM sys_stat_database;
```

## 性能基线阈值

| 指标 | 正常 | 警告 | 严重 |
|------|------|------|------|
| Buffer命中率 | >99% | 95-99% | <95% |
| 等待事件数 | <5 | 5-20 | >20 |
| WAL生成速率 | <10MB/min | 10-50MB/min | >50MB/min |
| 活跃长事务 | 0 | 1-3 | >3 |
| 临时文件数 | 0 | 1-10 | >10 |

## 输出格式

分析报告应包含：性能瓶颈定位、TOP SQL分析、等待事件诊断、缓存效率评估、锁争用分析、优化建议优先级排序。
