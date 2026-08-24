---
name: "db-mysql-perfschema-deepdive"
description: "MySQL Performance Schema深度诊断技能（只读）。核心能力：等待事件TOP分析、语句摘要统计（digest）、内存分配追踪、事务监控、文件I/O分析、锁等待诊断、复制延迟诊断、自定义instrumentation配置。适用场景：性能瓶颈深度定位、内存泄漏诊断、事务阻塞分析、I/O热点排查、Performance Schema调优。禁用场景：仅只读查询与分析，不修改Performance Schema配置参数，不终止会话。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "diagnosis_type"
    type: "string"
    required: true
    default: ""
    desc: "诊断类型：wait_events/statements/memory/transactions/file_io/locks/replication"
  - name: "time_range"
    type: "string"
    required: false
    default: "current"
    desc: "时间范围：current(当前快照)/history(历史)/since_startup(启动以来)"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL Performance Schema 深度诊断

> 利用Performance Schema和sys schema进行深度性能诊断，覆盖等待事件、语句、内存、事务、文件I/O、锁、复制七大维度。

## 核心能力
- 等待事件TOP分析（定位性能瓶颈根因）
- 语句摘要统计（digest文本+执行统计+首次/最后一次执行时间）
- 内存分配追踪（按线程/用户/库/语句维度分析内存使用）
- 事务监控（长事务、锁等待事务、事务生命周期）
- 文件I/O分析（热点文件、I/O延迟分布）
- 锁等待诊断（MDL锁、行锁等待链）
- 复制延迟诊断（Performance Schema视角的复制监控）
- 自定义instrumentation配置评估

## 适用场景
- 性能瓶颈深度定位（CPU/IO/锁/内存）
- 内存泄漏诊断
- 事务阻塞与死锁根因分析
- I/O热点文件排查
- Performance Schema自身配置调优

## 禁用场景 / 安全边界
- 仅只读查询与分析
- 不修改Performance Schema配置参数（setup_instruments/setup_consumers）
- 不终止会话
- 不调用其他Skill，自包含

## 前置检查
```sql
-- 检查Performance Schema是否启用
SELECT @@performance_schema;

-- 检查关键消费者是否启用
SELECT NAME, ENABLED FROM performance_schema.setup_consumers
WHERE NAME IN (
  'events_waits_current', 'events_waits_history_long',
  'events_statements_current', 'events_statements_history_long',
  'events_transactions_current', 'events_transactions_history_long',
  'memory_summary_by_thread_by_event_name',
  'file_summary_by_event_name'
);

-- 检查instrument启用情况
SELECT COUNT(*) AS total, 
       SUM(IF(ENABLED='YES',1,0)) AS enabled,
       SUM(IF(TIMED='YES',1,0)) AS timed
FROM performance_schema.setup_instruments;

-- 检查sys schema可用性
SELECT COUNT(*) FROM sys.sys_config;
```

## 1. 等待事件TOP分析（wait_events）
```sql
-- TOP 20 等待事件（按总等待时间）
SELECT EVENT_NAME, COUNT_STAR,
       ROUND(SUM_TIMER_WAIT/1000000000000, 2) AS total_wait_sec,
       ROUND(AVG_TIMER_WAIT/1000000000, 2) AS avg_wait_ms,
       ROUND(MAX_TIMER_WAIT/1000000000, 2) AS max_wait_ms
FROM performance_schema.events_waits_summary_global_by_event_name
WHERE EVENT_NAME NOT LIKE '%wait/synch/mutex%'  -- 排除低价值mutex
  AND COUNT_STAR > 0
ORDER BY SUM_TIMER_WAIT DESC
LIMIT 20;

-- 按线程维度的等待事件TOP
SELECT thread.EVENT_NAME AS thread_name,
       ew.EVENT_NAME,
       ew.COUNT_STAR,
       ROUND(ew.SUM_TIMER_WAIT/1000000000000, 2) AS total_wait_sec
FROM performance_schema.events_waits_summary_by_thread_by_event_name ew
JOIN performance_schema.threads thread ON ew.THREAD_ID = thread.THREAD_ID
WHERE thread.PROCESSLIST_ID IS NOT NULL
  AND ew.COUNT_STAR > 0
ORDER BY ew.SUM_TIMER_WAIT DESC
LIMIT 20;

-- sys schema 简化版
SELECT * FROM sys.waits_by_host_by_latency
WHERE host NOT LIKE '%localhost%'
ORDER BY total_latency DESC LIMIT 10;
```

## 2. 语句摘要统计（statements）
```sql
-- TOP 20 正常化SQL（按总执行时间）
SELECT DIGEST_TEXT,
       COUNT_STAR AS exec_count,
       ROUND(SUM_TIMER_WAIT/1000000000000, 2) AS total_time_sec,
       ROUND(AVG_TIMER_WAIT/1000000000, 2) AS avg_time_ms,
       ROUND(MAX_TIMER_WAIT/1000000000, 2) AS max_time_ms,
       SUM_ROWS_EXAMINED AS rows_examined,
       SUM_ROWS_SENT AS rows_sent,
       ROUND(SUM_ROWS_EXAMINED/NULLIF(SUM_ROWS_SENT,0), 0) AS rows_examined_per_row,
       FIRST_SEEN, LAST_SEEN
FROM performance_schema.events_statements_summary_by_digest
WHERE DIGEST_TEXT IS NOT NULL
ORDER BY SUM_TIMER_WAIT DESC
LIMIT 20;

-- 全表扫描SQL检测
SELECT DIGEST_TEXT, COUNT_STAR,
       SUM_ROWS_EXAMINED,
       ROUND(SUM_TIMER_WAIT/1000000000000, 2) AS total_time_sec
FROM performance_schema.events_statements_summary_by_digest
WHERE SUM_ROWS_EXAMINED > 100000
  AND SUM_ROWS_SENT > 0
  AND ROUND(SUM_ROWS_EXAMINED/NULLIF(SUM_ROWS_SENT,0), 0) > 100
ORDER BY SUM_ROWS_EXAMINED DESC
LIMIT 20;

-- 临时表使用分析
SELECT DIGEST_TEXT, COUNT_STAR,
       SUM_CREATED_TMP_DISK_TABLES AS disk_tmp_tables,
       SUM_CREATED_TMP_TABLES AS mem_tmp_tables
FROM performance_schema.events_statements_summary_by_digest
WHERE SUM_CREATED_TMP_DISK_TABLES > 0
ORDER BY SUM_CREATED_TMP_DISK_TABLES DESC
LIMIT 10;

-- 95th percentile 延迟分析
SELECT SCHEMA_NAME, DIGEST_TEXT,
       COUNT_STAR,
       sys.format_time(AVG_TIMER_WAIT) AS avg_latency,
       sys.format_time(P95) AS p95_latency,
       sys.format_time(P99) AS p99_latency
FROM (
  SELECT SCHEMA_NAME, DIGEST_TEXT, COUNT_STAR, AVG_TIMER_WAIT,
    PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY TIMER_WAIT) OVER () AS P95,
    PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY TIMER_WAIT) OVER () AS P99
  FROM performance_schema.events_statements_history_long
  WHERE DIGEST_TEXT IS NOT NULL
) t
GROUP BY SCHEMA_NAME, DIGEST_TEXT
ORDER BY P99 DESC LIMIT 10;
```

## 3. 内存分配追踪（memory）
```sql
-- 按事件名维度的内存使用TOP
SELECT EVENT_NAME,
       CURRENT_COUNT_USED,
       CURRENT_NUMBER_OF_BYTES_USED AS current_bytes,
       ROUND(CURRENT_NUMBER_OF_BYTES_USED/1024/1024, 2) AS current_mb,
       HIGH_NUMBER_OF_BYTES_USED AS high_bytes,
       ROUND(HIGH_NUMBER_OF_BYTES_USED/1024/1024, 2) AS high_mb
FROM performance_schema.memory_summary_global_by_event_name
WHERE CURRENT_NUMBER_OF_BYTES_USED > 0
ORDER BY CURRENT_NUMBER_OF_BYTES_USED DESC
LIMIT 20;

-- 按线程维度的内存使用
SELECT thread.PROCESSLIST_ID AS conn_id,
       thread.PROCESSLIST_USER AS user,
       thread.PROCESSLIST_DB AS db,
       mem.EVENT_NAME,
       ROUND(mem.CURRENT_NUMBER_OF_BYTES_USED/1024/1024, 2) AS current_mb
FROM performance_schema.memory_summary_by_thread_by_event_name mem
JOIN performance_schema.threads thread ON mem.THREAD_ID = thread.THREAD_ID
WHERE thread.PROCESSLIST_ID IS NOT NULL
  AND mem.CURRENT_NUMBER_OF_BYTES_USED > 1048576  -- > 1MB
ORDER BY mem.CURRENT_NUMBER_OF_BYTES_USED DESC
LIMIT 20;

-- sys schema 内存视图
SELECT * FROM sys.memory_global_by_current_bytes
WHERE current_count > 0
ORDER BY current_number_of_bytes_used DESC LIMIT 15;
```

## 4. 事务监控（transactions）
```sql
-- 活跃事务列表
SELECT thread.PROCESSLIST_ID AS conn_id,
       thread.PROCESSLIST_USER AS user,
       thread.PROCESSLIST_HOST AS host,
       thread.PROCESSLIST_DB AS db,
       thread.PROCESSLIST_TIME AS time_sec,
       thread.PROCESSLIST_STATE AS state,
       trx.STATE,
       trx.ACCESS_MODE,
       trx.ISOLATION_LEVEL,
       trx.AUTOCOMMIT,
       trx.NUMBER_OF_SAVEPOINTS,
       trx.LOCK_DURATION,
       sys.format_time(trx.TIMER_WAIT) AS duration
FROM performance_schema.events_transactions_current trx
JOIN performance_schema.threads thread ON trx.THREAD_ID = thread.THREAD_ID
WHERE trx.STATE = 'ACTIVE'
ORDER BY trx.TIMER_WAIT DESC;

-- 长事务（超过60秒）
SELECT thread.PROCESSLIST_ID AS conn_id,
       thread.PROCESSLIST_USER AS user,
       thread.PROCESSLIST_INFO AS query,
       sys.format_time(trx.TIMER_WAIT) AS duration,
       trx.STATE
FROM performance_schema.events_transactions_current trx
JOIN performance_schema.threads thread ON trx.THREAD_ID = thread.THREAD_ID
WHERE trx.STATE = 'ACTIVE'
  AND trx.TIMER_WAIT > 60000000000000  -- > 60 seconds
ORDER BY trx.TIMER_WAIT DESC;

-- 事务历史统计
SELECT thread.PROCESSLIST_USER AS user,
       COUNT(*) AS trx_count,
       sys.format_time(AVG(trx.TIMER_WAIT)) AS avg_duration,
       sys.format_time(MAX(trx.TIMER_WAIT)) AS max_duration,
       SUM(IF(trx.STATE='COMMITTED',1,0)) AS committed,
       SUM(IF(trx.STATE='ROLLED BACK',1,0)) AS rolled_back
FROM performance_schema.events_transactions_history_long trx
JOIN performance_schema.threads thread ON trx.THREAD_ID = thread.THREAD_ID
WHERE thread.PROCESSLIST_USER IS NOT NULL
GROUP BY thread.PROCESSLIST_USER;
```

## 5. 文件I/O分析（file_io）
```sql
-- 文件I/O延迟分布TOP
SELECT FILE_NAME,
       COUNT_READ, COUNT_WRITE,
       ROUND(SUM_TIMER_READ/1000000000, 2) AS total_read_ms,
       ROUND(AVG_TIMER_READ/1000000000, 2) AS avg_read_ms,
       ROUND(MAX_TIMER_READ/1000000000, 2) AS max_read_ms,
       ROUND(SUM_TIMER_WRITE/1000000000, 2) AS total_write_ms,
       ROUND(AVG_TIMER_WRITE/1000000000, 2) AS avg_write_ms
FROM performance_schema.file_summary_by_instance
WHERE COUNT_READ > 0 OR COUNT_WRITE > 0
ORDER BY (SUM_TIMER_READ + SUM_TIMER_WRITE) DESC
LIMIT 20;

-- 按事件类型汇总I/O
SELECT EVENT_NAME,
       COUNT_READ, COUNT_WRITE,
       ROUND(SUM_TIMER_READ/1000000000000, 2) AS total_read_sec,
       ROUND(SUM_TIMER_WRITE/1000000000000, 2) AS total_write_sec,
       SUM_NUMBER_OF_BYTES_READ AS bytes_read,
       SUM_NUMBER_OF_BYTES_WRITE AS bytes_written
FROM performance_schema.file_summary_by_event_name
WHERE COUNT_READ > 0 OR COUNT_WRITE > 0
ORDER BY (SUM_TIMER_READ + SUM_TIMER_WRITE) DESC;

-- sys schema I/O视图
SELECT * FROM sys.io_global_by_file_by_latency
ORDER BY total_latency DESC LIMIT 15;
```

## 6. 锁等待诊断（locks）
```sql
-- MDL锁等待
SELECT OBJECT_SCHEMA, OBJECT_NAME, OBJECT_TYPE,
       LOCK_TYPE, LOCK_DURATION, LOCK_STATUS,
       OWNER_THREAD_ID,
       sys.format_time(TIMER_WAIT) AS wait_time
FROM performance_schema.metadata_locks
WHERE LOCK_STATUS = 'PENDING'
ORDER BY TIMER_WAIT DESC;

-- 行锁等待（需启用data_locks消费者）
SELECT * FROM performance_schema.data_lock_waits
ORDER BY THREAD_ID;

-- 锁等待链（谁阻塞了谁）
SELECT r.THREAD_ID AS waiting_thread_id,
       r.PROCESSLIST_ID AS waiting_conn_id,
       r.PROCESSLIST_USER AS waiting_user,
       r.PROCESSLIST_INFO AS waiting_query,
       b.THREAD_ID AS blocking_thread_id,
       b.PROCESSLIST_ID AS blocking_conn_id,
       b.PROCESSLIST_USER AS blocking_user,
       b.PROCESSLIST_INFO AS blocking_query,
       b.PROCESSLIST_TIME AS blocking_time_sec
FROM performance_schema.threads r
JOIN performance_schema.metadata_locks ml ON r.THREAD_ID = ml.OWNER_THREAD_ID AND ml.LOCK_STATUS = 'PENDING'
JOIN performance_schema.metadata_locks mlb ON ml.OBJECT_SCHEMA = mlb.OBJECT_SCHEMA 
  AND ml.OBJECT_NAME = mlb.OBJECT_NAME AND mlb.LOCK_STATUS = 'GRANTED'
JOIN performance_schema.threads b ON mlb.OWNER_THREAD_ID = b.THREAD_ID
WHERE r.PROCESSLIST_ID IS NOT NULL
ORDER BY r.PROCESSLIST_TIME DESC;
```

## 7. 复制延迟诊断（replication）
```sql
-- 复制连接状态（Performance Schema视角）
SELECT CHANNEL_NAME, SERVICE_STATE,
       LAST_ERROR_NUMBER, LAST_ERROR_MESSAGE,
       sys.format_time(LAST_QUEUED_TRANSACTION_START_QUEUE_BUFFER) AS last_trx_buffer_time,
       sys.format_time(LAST_QUEUED_TRANSACTION_END_QUEUE_TIMER - LAST_QUEUED_TRANSACTION_START_QUEUE_TIMER) AS last_trx_queue_time
FROM performance_schema.replication_connection_status;

-- SQL线程应用状态
SELECT CHANNEL_NAME, SERVICE_STATE,
       LAST_APPLIED_TRANSACTION,
       sys.format_time(LAST_APPLIED_TRANSACTION_IMMEDIATE_COMMIT_TO_END_APPLY_TIMER) AS apply_latency,
       APPLYING_TRANSACTION,
       sys.format_time(APPLYING_TRANSACTION_IMMEDIATE_COMMIT_TO_NOW_TIMER) AS current_apply_time
FROM performance_schema.replication_applier_status_by_worker;

-- 复制延迟历史趋势
SELECT * FROM sys.replication_applier_status_by_worker
WHERE SERVICE_STATE = 'ON';
```

## Performance Schema配置评估
```sql
-- 当前消费者配置
SELECT NAME, ENABLED FROM performance_schema.setup_consumers
ORDER BY NAME;

-- 当前instrument启用率
SELECT 
  SUBSTRING_INDEX(EVENT_NAME, '/', 2) AS instrument_group,
  COUNT(*) AS total,
  SUM(IF(ENABLED='YES',1,0)) AS enabled,
  SUM(IF(TIMED='YES',1,0)) AS timed,
  ROUND(SUM(IF(ENABLED='YES',1,0))/COUNT(*)*100, 1) AS enabled_pct
FROM performance_schema.setup_instruments
GROUP BY instrument_group
ORDER BY instrument_group;

-- 内存缓冲区使用情况
SELECT SUBSYSTEM, ALLOCATED_BLOCKS, ALLOCATED_BYTES,
       ROUND(ALLOCATED_BYTES/1024/1024, 2) AS allocated_mb
FROM performance_schema.memory_summary_global_by_event_name
WHERE EVENT_NAME LIKE 'memory/performance_schema/%'
ORDER BY ALLOCATED_BYTES DESC;
```

## 异常处理
- Performance Schema未启用：提示检查my.cnf中`performance_schema=ON`
- 消费者未开启：列出需启用的消费者名称，提示由DBA通过`UPDATE setup_consumers SET ENABLED='YES'`开启
- 历史数据不足：调整`performance_schema_events_statements_history_long_size`等参数
- 内存开销过大：评估减少消费者或降低digest表大小
