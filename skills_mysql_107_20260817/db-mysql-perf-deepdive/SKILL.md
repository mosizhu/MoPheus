---
name: "db-mysql-perf-deepdive"
description: "MySQL性能深度分析技能。通过Performance Schema、sys schema、InnoDB状态、Processlist等多维度深度性能分析，定位性能瓶颈根因。禁用场景：不修改任何配置参数、不终止会话、仅只读采集与分析、不调用其他Skill。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "analysis_dimension"
    type: "string"
    required: false
    default: "all"
    desc: "分析维度：wait_event（等待事件）/top_sql（TOP SQL）/buffer_pool（缓冲池）/lock（锁争用）/temp（临时表）/session（连接线程）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---
# MySQL 性能深度分析

## 核心能力

通过Performance Schema等待事件分析、sys schema TOP SQL诊断、InnoDB Buffer Pool深度分析、锁争用诊断、临时表与排序分析、连接与线程分析等多维度深度性能分析，定位性能瓶颈根因。

## 适用场景

- 性能瓶颈深度定位
- 慢查询根因分析
- 系统级性能调优前置分析
- 容量规划性能基线采集

## 禁用场景

- 不修改任何配置参数
- 不终止会话
- 仅只读采集与分析

## 深度分析查询参考

### 1. 等待事件深度分析

```sql
-- TOP等待事件（按总等待时间）
SELECT event_name, count_star,
       round(sum_timer_wait/1000000000000, 2) as total_sec,
       round(avg_timer_wait/1000000000, 2) as avg_ms
FROM performance_schema.events_waits_summary_global_by_event_name
WHERE event_name NOT LIKE '%wait/synch/mutex%' 
  AND event_name NOT LIKE '%wait/synch/rwlock%'
ORDER BY sum_timer_wait DESC
LIMIT 20;

-- 按文件维度的IO等待
SELECT file_name, event_name,
       count_star,
       round(sum_timer_wait/1000000000, 2) as total_ms
FROM performance_schema.file_summary_by_event_name f
JOIN performance_schema.file_summary_by_instance i USING(file_handle)
ORDER BY sum_timer_wait DESC
LIMIT 20;
```

### 2. TOP SQL深度分析

```sql
-- 按执行时间排序TOP SQL（sys schema）
SELECT db, query_text,
       exec_count,
       round(total_latency/1000000000, 2) as total_sec,
       round(avg_latency/1000000, 2) as avg_ms,
       round(max_latency/1000000, 2) as max_ms,
       rows_sent, rows_examined,
       round(rows_examined/NULLIF(rows_sent,0), 0) as rows_examined_per_sent
FROM sys.statements_with_runtimes_in_95th_percentile
ORDER BY total_latency DESC
LIMIT 20;

-- 全表扫描TOP SQL
SELECT * FROM sys.statements_with_full_table_scans
ORDER BY rows_examined DESC
LIMIT 20;
```

### 3. InnoDB Buffer Pool深度分析

```sql
-- Buffer Pool总体统计
SELECT * FROM sys.innodb_buffer_stats_by_table
ORDER BY pages DESC
LIMIT 20;

-- Buffer Pool状态
SELECT * FROM information_schema.INNODB_BUFFER_POOL_STATS;

-- Buffer Pool大小与使用
SELECT @@innodb_buffer_pool_size as total_bytes,
       @@innodb_buffer_pool_pages_total as total_pages,
       @@innodb_buffer_pool_pages_data as data_pages,
       @@innodb_buffer_pool_pages_free as free_pages,
       ROUND(@@innodb_buffer_pool_pages_data / @@innodb_buffer_pool_pages_total * 100, 2) as usage_pct;
```

### 4. 锁争用深度分析

```sql
-- 当前锁等待
SELECT * FROM sys.innodb_lock_waits;

-- MDL锁等待
SELECT * FROM performance_schema.metadata_locks
WHERE lock_status = 'PENDING';

-- 行锁等待统计
SELECT event_name, count_star,
       round(sum_timer_wait/1000000000, 2) as total_ms
FROM performance_schema.events_waits_summary_global_by_event_name
WHERE event_name LIKE 'wait/lock/row-lock%'
ORDER BY sum_timer_wait DESC;
```

### 5. 临时表与排序分析

```sql
-- 临时表使用
SELECT * FROM sys.memory_global_by_current_bytes
WHERE event_name LIKE '%temp%' LIMIT 20;

-- 排序统计
SELECT * FROM sys.statements_with_sorting
ORDER BY total_latency DESC
LIMIT 20;
```

## 性能基线阈值

| 指标 | 正常 | 警告 | 严重 |
|------|------|------|------|
| Buffer Pool命中率 | >99% | 95-99% | <95% |
| 活跃等待事件 | <5 | 5-20 | >20 |
| 全表扫描SQL | 0 | 1-5 | >5 |
| 行锁等待 | 0 | 1-5 | >5 |
| 临时表(磁盘) | 0 | 1-10 | >10 |
| 活跃连接/上限 | <50% | 50-80% | >80% |
