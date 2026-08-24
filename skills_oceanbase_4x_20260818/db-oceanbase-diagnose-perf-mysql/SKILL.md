---
name: "db-oceanbase-diagnose-perf-mysql"
description: "OceanBase MySQL 租户综合性能诊断技能。核心能力：实例概览（版本/资源/运行状态）、会话与连接分析（活跃会话/连接数/事务状态）、SQL 负载分析（TOP N SQL/执行计划解读/耗时分解）、锁与等待分析（行锁/等待事件/等待链）、内存与缓存分析（MemStore/Plan Cache/Buffer Pool 命中率）、IO 与磁盘分析（IOPS/吞吐量/磁盘使用率）、配置参数巡检（关键性能参数合理性检查）、系统资源使用（CPU/内存/网络）。适用场景：MySQL 租户下的综合性能诊断、数据库健康度巡检、多维度性能瓶颈定位、容量评估基线采集、异常排查初筛。功能限制：本技能仅做查询与参考，不创建索引、不修改 SQL、不调整系统参数、不终止会话、不刷新统计信息、不清理缓存。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "OceanBase 实例地址（host:port）"
  - name: "top_n"
    type: "integer"
    required: false
    default: 10
    desc: "TOP N SQL 数量"
  - name: "time_range_minutes"
    type: "integer"
    required: false
    default: 60
    desc: "SQL 审计分析时间范围（分钟）"
  - name: "diagnose_scope"
    type: "string"
    required: false
    default: "full"
    desc: "诊断范围：full（全维度）/ sql（仅 SQL 负载）/ lock（仅锁与等待）/ memory（仅内存与缓存）/ io（仅 IO 与磁盘）/ overview（仅概览与配置）"
support_db: oceanbase-4.x-mysql
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-18"
---

# OceanBase MySQL 租户综合性能诊断

本技能为只读综合诊断技能，覆盖实例概览、SQL 负载、锁与等待、内存缓存、IO 磁盘、配置参数六大维度，一次性产出数据库性能健康度报告（不执行任何变更）。仅适用于 MySQL 租户模式。

---

## 核心能力
- **实例概览**：版本信息、运行时长、租户资源规格、核心参数
- **会话与连接**：活跃会话数、连接数上限与使用率、长事务检测、会话状态分布
- **SQL 负载分析**：从 `oceanbase.gv$ob_sql_audit` 排查 TOP N SQL，含执行计划解读、耗时分解、等待事件
- **锁与等待分析**：当前行锁等待（`gv$lock_wait_stat`）、等待事件分析（`gv$session_wait`）、死锁历史（`gv$ob_deadlock_event_history`）
- **内存与缓存**：MemStore 使用率、Plan Cache 命中率、Buffer Pool 命中率、内存使用趋势
- **IO 与磁盘**：IOPS、读写吞吐量、磁盘使用率、IO 等待时间
- **配置参数巡检**：关键性能参数合理性检查（内存、并发、缓存、IO 等）

## 适用场景
- 数据库综合性能健康度巡检
- 多维度性能瓶颈定位（CPU / IO / 内存 / 锁 / 网络）
- 容量评估基线采集（会话数、连接数、IOPS、吞吐量）
- 异常排查初筛（通过多维度交叉分析快速定位异常方向）
- 上线前性能基线检查
- 日常运维巡检报告生成

## 功能限制 / 安全边界
- 不创建索引（不执行 CREATE / ALTER ADD INDEX）
- 不修改 SQL 语句
- 不刷新统计信息（不执行 ANALYZE TABLE）
- 不调整系统参数（不执行 ALTER SYSTEM SET）
- 不清除缓存（不执行 ALTER SYSTEM FLUSH PLAN CACHE / MEMSTORE）
- 不终止会话（不执行 KILL）
- 不调用其它 Skill、不自动修复、仅按需手动触发
- 仅适用于 MySQL 租户模式，Oracle 租户请使用 `db-oceanbase-diagnose-perf-oracle`

---

## 一、推理框架：综合性能诊断链

```
用户请求综合性能诊断 / 健康度巡检
    |
    v
[1] 实例概览
    | 版本信息、运行时长、租户规格、核心参数
    v
[2] 会话与连接诊断
    | 活跃会话分布、连接数使用率、长事务告警
    v
[3] SQL 负载诊断
    | oceanbase.gv$ob_sql_audit → TOP N SQL
    | 执行计划解读（gv$plan_cache_plan_explain）
    | 耗时分解（排队/解码/计划生成/执行/等待）
    v
[4] 锁与等待诊断
    | 当前锁等待链（gv$lock_wait_stat）
    | 等待事件分布（gv$session_wait）
    | 死锁历史（gv$ob_deadlock_event_history）
    v
[5] 内存与缓存诊断
    | MemStore 使用率
    | Plan Cache 命中率
    | Buffer Pool / KVCache 命中率
    v
[6] IO 与磁盘诊断
    | IOPS、读写吞吐量、IO 等待
    v
[7] 配置参数巡检
    | 内存、并发、缓存、IO 等关键参数合理性
    v
[8] 综合诊断结论与优化建议（参考，不执行）
```

---

## 二、核心诊断视图

| 视图 | 用途 | 说明 |
|------|------|------|
| `oceanbase.gv$ob_servers` | 服务器信息 | 版本、运行时长、资源状态 |
| `oceanbase.gv$unit` | 租户资源单元 | 租户 CPU/内存/IO 规格 |
| `oceanbase.gv$ob_processlist` | 会话列表 | 活跃会话、连接信息 |
| `oceanbase.gv$ob_sql_audit` | SQL 审计记录 | SQL 耗时、等待、分布式信息 |
| `oceanbase.gv$plan_cache_plan_explain` | 执行计划 | 计划缓存中的执行计划 |
| `oceanbase.gv$plan_cache_plan_stat` | 计划缓存统计 | 计划缓存命中率、大小 |
| `oceanbase.gv$lock_wait_stat` | 锁等待统计 | 当前锁等待关系 |
| `oceanbase.gv$session_wait` | 会话等待事件 | 当前会话等待事件 |
| `oceanbase.gv$ob_deadlock_event_history` | 死锁历史 | 死锁事件记录 |
| `oceanbase.gv$memstore` | MemStore 信息 | 内存存储使用率 |
| `oceanbase.gv$sysstat` | 系统统计 | 实时系统指标 |
| `oceanbase.gv$ob_parameters` | 参数配置 | 集群/租户参数 |

---

## 三、维度一：实例概览

### 3.1 版本与运行状态

```sql
SELECT
    SVR_IP,
    SVR_PORT,
    ZONE,
    SQL_PORT,
    STATUS,
    START_SERVICE_TIME,
    TIMESTAMPDIFF(DAY, START_SERVICE_TIME, NOW()) AS uptime_days,
    BUILD_VERSION
FROM oceanbase.gv$ob_servers;
```

### 3.2 租户资源规格

```sql
SELECT
    TENANT_ID,
    UNIT_CONFIG_NAME,
    MIN_CPU,
    MAX_CPU,
    ROUND(MEMORY_SIZE / 1024 / 1024 / 1024, 2) AS memory_gb,
    ROUND(LOG_DISK_SIZE / 1024 / 1024 / 1024, 2) AS log_disk_gb,
    MIN_IOPS,
    MAX_IOPS
FROM oceanbase.gv$unit;
```

### 3.3 关键参数一览

```sql
SELECT
    NAME,
    VALUE,
    INFO
FROM oceanbase.gv$ob_parameters
WHERE NAME IN (
    'memory_limit', 'system_memory', 'memory_limit_percentage',
    'cpu_quota_concurrency', 'workers_per_cpu_quota',
    'memstore_limit_percentage', 'freeze_trigger_percentage',
    'writing_throttling_trigger_percentage',
    'plan_cache_evict_interval',
    'enable_sql_audit', 'ob_sql_audit_percentage',
    'enable_perf_event', 'enable_record_trace_log',
    'datafile_disk_percentage', 'datafile_size',
    'clog_disk_usage_limit_percentage', 'clog_disk_utilization_threshold',
    'minor_freeze_times', 'major_freeze_duty_time',
    'enable_merge_by_turn', 'zone_merge_order',
    'large_query_threshold', 'large_query_worker_percentage'
);
```

---

## 四、维度二：会话与连接诊断

### 4.1 会话状态分布

```sql
SELECT
    STATE,
    COUNT(*) AS session_count
FROM oceanbase.gv$ob_processlist
GROUP BY STATE
ORDER BY session_count DESC;
```

### 4.2 活跃会话 TOP（按执行时间）

```sql
SELECT
    ID AS session_id,
    USER,
    HOST,
    DB,
    COMMAND,
    TIME AS active_sec,
    STATE,
    LEFT(INFO, 200) AS current_sql
FROM oceanbase.gv$ob_processlist
WHERE COMMAND != 'Sleep'
  AND TIME > 0
ORDER BY TIME DESC
LIMIT ${top_n};
```

### 4.3 连接数统计

```sql
SELECT
    COUNT(*) AS total_connections,
    SUM(CASE WHEN COMMAND != 'Sleep' THEN 1 ELSE 0 END) AS active_connections,
    SUM(CASE WHEN COMMAND = 'Sleep' THEN 1 ELSE 0 END) AS idle_connections
FROM oceanbase.gv$ob_processlist;
```

### 4.4 长事务检测

```sql
SELECT
    p.ID AS session_id,
    p.USER,
    p.DB,
    p.COMMAND,
    p.TIME AS active_sec,
    LEFT(p.INFO, 200) AS current_sql,
    t.TRANSACTION_ID,
    TIMESTAMPDIFF(SECOND, t.CTX_CREATE_TIME, NOW()) AS txn_duration_sec
FROM oceanbase.gv$ob_processlist p
LEFT JOIN oceanbase.gv$ob_transaction_participants t
    ON p.ID = t.SESSION_ID
    AND p.SVR_IP = t.SVR_IP
    AND p.SVR_PORT = t.SVR_PORT
WHERE t.STATE != 'COMMITTED'
  AND TIMESTAMPDIFF(SECOND, t.CTX_CREATE_TIME, NOW()) > 30
ORDER BY txn_duration_sec DESC
LIMIT 20;
```

---

## 五、维度三：SQL 负载诊断

### 5.1 TOP N 慢查询 — 按总耗时排序

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    SQL_ID,
    LEFT(QUERY_SQL, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(MAX(ELAPSED_TIME) / 1000000, 3) AS max_elapsed_sec,
    ROUND(AVG(EXECUTE_TIME) / 1000000, 3) AS avg_exec_sec,
    ROUND(AVG(QUEUE_TIME) / 1000000, 3) AS avg_queue_sec,
    ROUND(AVG(GET_PLAN_TIME) / 1000000, 3) AS avg_plan_sec,
    ROUND(AVG(AFFECTED_ROWS), 0) AS avg_affected_rows,
    ROUND(AVG(RETURN_ROWS), 0) AS avg_return_rows,
    AVG(IS_HIT_PLAN) AS plan_hit_ratio,
    TENANT_NAME,
    DB_NAME,
    USER_NAME
FROM oceanbase.gv$ob_sql_audit
WHERE REQUEST_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
  AND ELAPSED_TIME > 1000000
  AND IS_INNER_SQL = 0
GROUP BY SQL_ID
ORDER BY AVG(ELAPSED_TIME) DESC
LIMIT ${top_n};
```

### 5.2 TOP N SQL — 按 CPU 时间排序

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    SQL_ID,
    LEFT(QUERY_SQL, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(SUM(EXECUTE_TIME) / 1000000, 3) AS total_exec_sec,
    ROUND(AVG(EXECUTE_TIME) / 1000000, 3) AS avg_exec_sec,
    TENANT_NAME
FROM oceanbase.gv$ob_sql_audit
WHERE REQUEST_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
  AND IS_INNER_SQL = 0
GROUP BY SQL_ID
ORDER BY SUM(EXECUTE_TIME) DESC
LIMIT ${top_n};
```

### 5.3 TOP N SQL — 按执行次数排序

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    SQL_ID,
    LEFT(QUERY_SQL, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(AVG(EXECUTE_TIME) / 1000000, 3) AS avg_exec_sec
FROM oceanbase.gv$ob_sql_audit
WHERE REQUEST_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
  AND IS_INNER_SQL = 0
GROUP BY SQL_ID
ORDER BY COUNT(*) DESC
LIMIT ${top_n};
```

### 5.4 全表扫描 SQL 筛查

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    a.SQL_ID,
    LEFT(a.QUERY_SQL, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(a.ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(AVG(a.AFFECTED_ROWS), 0) AS avg_affected_rows,
    a.DB_NAME
FROM oceanbase.gv$ob_sql_audit a
WHERE a.REQUEST_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
  AND a.IS_INNER_SQL = 0
  AND EXISTS (
      SELECT 1 FROM oceanbase.gv$plan_cache_plan_explain p
      WHERE p.IP = a.SVR_IP
        AND p.PORT = a.SVR_PORT
        AND p.PLAN_ID = a.PLAN_HASH
        AND p.OPERATOR = 'TABLE SCAN'
  )
GROUP BY a.SQL_ID
ORDER BY AVG(a.ELAPSED_TIME) DESC
LIMIT ${top_n};
```

### 5.5 计划缓存命中率低的 SQL

```sql
SELECT
    SQL_ID,
    COUNT(*) AS total_exec,
    SUM(CASE WHEN IS_HIT_PLAN = 1 THEN 1 ELSE 0 END) AS hit_count,
    ROUND(SUM(CASE WHEN IS_HIT_PLAN = 1 THEN 1 ELSE 0 END) / COUNT(*) * 100, 2) AS hit_ratio_pct
FROM oceanbase.gv$ob_sql_audit
WHERE REQUEST_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
  AND IS_INNER_SQL = 0
GROUP BY SQL_ID
HAVING hit_ratio_pct < 70
ORDER BY total_exec DESC
LIMIT ${top_n};
```

### 5.6 耗时分解汇总

```sql
SELECT
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_total_sec,
    ROUND(AVG(EXECUTE_TIME) / 1000000, 3) AS avg_exec_sec,
    ROUND(AVG(QUEUE_TIME) / 1000000, 3) AS avg_queue_sec,
    ROUND(AVG(DECODE_TIME) / 1000000, 3) AS avg_decode_sec,
    ROUND(AVG(GET_PLAN_TIME) / 1000000, 3) AS avg_plan_sec,
    ROUND(AVG(NET_WAIT_TIME) / 1000000, 3) AS avg_net_wait_sec,
    ROUND(AVG(NET_TIME) / 1000000, 3) AS avg_net_sec,
    ROUND(AVG(TOTAL_WAIT_TIME_MICRO) / 1000000, 3) AS avg_total_wait_sec,
    ROUND(AVG(APPLICATION_WAIT_TIME) / 1000000, 3) AS avg_app_wait_sec,
    ROUND(AVG(CONCURRENCY_WAIT_TIME) / 1000000, 3) AS avg_concurrency_wait_sec,
    ROUND(AVG(USER_IO_WAIT_TIME) / 1000000, 3) AS avg_io_wait_sec,
    AVG(IS_HIT_PLAN) AS overall_plan_hit_ratio
FROM oceanbase.gv$ob_sql_audit
WHERE REQUEST_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
  AND IS_INNER_SQL = 0;
```

---

## 六、维度四：锁与等待诊断

### 6.1 当前锁等待链

```sql
SELECT
    w.SVR_IP,
    w.TRANSACTION_ID AS waiting_txn,
    w.BLOCKED_TRANSACTION_ID AS holding_txn,
    w.LOCK_KEY,
    w.LOCK_MODE,
    ROUND(w.WAIT_TIME_MICRO / 1000000, 3) AS wait_sec,
    w.WAIT_START_TIME
FROM oceanbase.gv$lock_wait_stat w
ORDER BY wait_sec DESC
LIMIT 50;
```

### 6.2 锁等待阻塞会话详情

```sql
SELECT
    w.TRANSACTION_ID AS waiting_txn,
    w.BLOCKED_TRANSACTION_ID AS holding_txn,
    ROUND(w.WAIT_TIME_MICRO / 1000000, 3) AS wait_sec,
    w.LOCK_KEY,
    w.LOCK_MODE,
    p.ID AS session_id,
    p.USER AS user_name,
    p.DB AS db_name,
    LEFT(p.INFO, 200) AS current_sql,
    p.TIME AS session_active_sec
FROM oceanbase.gv$lock_wait_stat w
LEFT JOIN oceanbase.gv$ob_processlist p
    ON w.SVR_IP = p.SVR_IP
    AND w.SVR_PORT = p.SVR_PORT
    AND w.SESSION_ID = p.ID
ORDER BY w.WAIT_TIME_MICRO DESC
LIMIT 50;
```

### 6.3 等待事件分布

```sql
SELECT
    EVENT,
    WAIT_CLASS,
    COUNT(*) AS session_count,
    ROUND(AVG(WAIT_TIME_MICRO) / 1000000, 3) AS avg_wait_sec,
    ROUND(SUM(WAIT_TIME_MICRO) / 1000000, 3) AS total_wait_sec
FROM oceanbase.gv$session_wait
WHERE WAIT_TIME_MICRO > 0
GROUP BY EVENT, WAIT_CLASS
ORDER BY total_wait_sec DESC
LIMIT 20;
```

### 6.4 等待类分布汇总

```sql
SELECT
    WAIT_CLASS,
    COUNT(*) AS session_count,
    ROUND(SUM(WAIT_TIME_MICRO) / 1000000, 3) AS total_wait_sec,
    ROUND(SUM(WAIT_TIME_MICRO) / SUM(SUM(WAIT_TIME_MICRO)) OVER() * 100, 2) AS wait_pct
FROM oceanbase.gv$session_wait
WHERE WAIT_TIME_MICRO > 0
GROUP BY WAIT_CLASS
ORDER BY total_wait_sec DESC;
```

### 6.5 死锁历史事件

```sql
SELECT
    EVENT_ID,
    SVR_IP,
    TRANSACTION_ID1,
    TRANSACTION_ID2,
    VICTIM_TRANSACTION_ID,
    LOCK_KEY,
    LOCK_MODE,
    REPORT_TIME
FROM oceanbase.gv$ob_deadlock_event_history
WHERE REPORT_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
ORDER BY REPORT_TIME DESC
LIMIT 20;
```

---

## 七、维度五：内存与缓存诊断

### 7.1 MemStore 使用率

```sql
SELECT
    SVR_IP,
    TENANT_ID,
    ROUND(SUM(TOTAL) / 1024 / 1024 / 1024, 2) AS total_gb,
    ROUND(SUM(USED) / 1024 / 1024 / 1024, 2) AS used_gb,
    ROUND(SUM(USED) / NULLIF(SUM(TOTAL), 0) * 100, 2) AS used_pct
FROM oceanbase.gv$memstore
GROUP BY SVR_IP, TENANT_ID;
```

### 7.2 Plan Cache 统计

```sql
SELECT
    SVR_IP,
    SVR_PORT,
    COUNT(*) AS plan_count,
    ROUND(SUM(MEM_USED) / 1024 / 1024, 2) AS mem_used_mb,
    ROUND(AVG(EXECUTIONS), 0) AS avg_executions,
    ROUND(AVG(HIT_COUNT), 0) AS avg_hit_count
FROM oceanbase.gv$plan_cache_plan_stat
GROUP BY SVR_IP, SVR_PORT;
```

### 7.3 Plan Cache 命中率

```sql
SELECT
    ROUND(AVG(IS_HIT_PLAN) * 100, 2) AS plan_cache_hit_ratio_pct
FROM oceanbase.gv$ob_sql_audit
WHERE REQUEST_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
  AND IS_INNER_SQL = 0;
```

### 7.4 KVCache 命中率

```sql
SELECT
    NAME AS cache_name,
    ROUND(HIT_RATIO * 100, 2) AS hit_ratio_pct,
    ROUND(CACHE_SIZE / 1024 / 1024 / 1024, 2) AS cache_size_gb
FROM oceanbase.gv$ob_kvcache
ORDER BY CACHE_SIZE DESC;
```

### 7.5 内存使用概览

```sql
SELECT
    STAT_NAME,
    ROUND(VALUE / 1024 / 1024 / 1024, 2) AS value_gb
FROM oceanbase.gv$sysstat
WHERE STAT_NAME IN (
    'memstore used', 'memstore limit',
    'kvcache used', 'kvcache limit',
    'plan cache used', 'plan cache limit'
)
  AND VALUE > 0
ORDER BY STAT_NAME;
```

---

## 八、维度六：IO 与磁盘诊断

### 8.1 IO 统计指标

```sql
SELECT
    STAT_NAME,
    ROUND(SUM(VALUE), 0) AS total_value
FROM oceanbase.gv$sysstat
WHERE STAT_NAME IN (
    'io read count', 'io write count',
    'io read bytes', 'io write bytes',
    'io read delay', 'io write delay',
    'io read time', 'io write time',
    'io wait time'
)
GROUP BY STAT_NAME
ORDER BY total_value DESC;
```

### 8.2 IOPS 与吞吐量（按 SVR_IP）

```sql
SELECT
    SVR_IP,
    SVR_PORT,
    ROUND(SUM(CASE WHEN STAT_NAME = 'io read count' THEN VALUE END), 0) AS total_io_read,
    ROUND(SUM(CASE WHEN STAT_NAME = 'io write count' THEN VALUE END), 0) AS total_io_write,
    ROUND(SUM(CASE WHEN STAT_NAME = 'io read bytes' THEN VALUE END) / 1024 / 1024 / 1024, 2) AS io_read_gb,
    ROUND(SUM(CASE WHEN STAT_NAME = 'io write bytes' THEN VALUE END) / 1024 / 1024 / 1024, 2) AS io_write_gb,
    ROUND(SUM(CASE WHEN STAT_NAME = 'io read delay' THEN VALUE END) / 1000, 2) AS io_read_delay_ms,
    ROUND(SUM(CASE WHEN STAT_NAME = 'io write delay' THEN VALUE END) / 1000, 2) AS io_write_delay_ms
FROM oceanbase.gv$sysstat
WHERE STAT_NAME IN (
    'io read count', 'io write count',
    'io read bytes', 'io write bytes',
    'io read delay', 'io write delay'
)
GROUP BY SVR_IP, SVR_PORT;
```

### 8.3 磁盘使用率

```sql
SELECT
    SVR_IP,
    SVR_PORT,
    ZONE,
    ROUND(DATA_DISK_CAPACITY / 1024 / 1024 / 1024, 2) AS data_disk_total_gb,
    ROUND(DATA_DISK_IN_USE / 1024 / 1024 / 1024, 2) AS data_disk_used_gb,
    ROUND(DATA_DISK_IN_USE / NULLIF(DATA_DISK_CAPACITY, 0) * 100, 2) AS data_disk_used_pct
FROM oceanbase.gv$ob_servers;
```

---

## 九、维度七：配置参数巡检

### 9.1 内存相关参数

```sql
SELECT
    NAME,
    VALUE,
    CASE NAME
        WHEN 'memory_limit' THEN IF(CAST(VALUE AS UNSIGNED) < 4 * 1024 * 1024 * 1024, '偏低', '正常')
        WHEN 'memstore_limit_percentage' THEN IF(CAST(VALUE AS UNSIGNED) > 80, '偏高', '正常')
        WHEN 'freeze_trigger_percentage' THEN IF(CAST(VALUE AS UNSIGNED) > 70, '偏高', '正常')
        WHEN 'system_memory' THEN IF(CAST(VALUE AS UNSIGNED) < 2 * 1024 * 1024 * 1024, '偏低', '正常')
        ELSE '—'
    END AS suggestion
FROM oceanbase.gv$ob_parameters
WHERE NAME IN (
    'memory_limit', 'memory_limit_percentage',
    'system_memory', 'memstore_limit_percentage',
    'freeze_trigger_percentage', 'writing_throttling_trigger_percentage'
);
```

### 9.2 并发与线程参数

```sql
SELECT
    NAME,
    VALUE,
    CASE NAME
        WHEN 'cpu_quota_concurrency' THEN IF(CAST(VALUE AS UNSIGNED) < 2, '偏低', '正常')
        WHEN 'workers_per_cpu_quota' THEN IF(CAST(VALUE AS UNSIGNED) < 5, '偏低', '正常')
        ELSE '—'
    END AS suggestion
FROM oceanbase.gv$ob_parameters
WHERE NAME IN (
    'cpu_quota_concurrency', 'workers_per_cpu_quota',
    'large_query_threshold', 'large_query_worker_percentage'
);
```

### 9.3 审计与日志参数

```sql
SELECT
    NAME,
    VALUE,
    INFO
FROM oceanbase.gv$ob_parameters
WHERE NAME IN (
    'enable_sql_audit', 'ob_sql_audit_percentage',
    'enable_perf_event', 'enable_record_trace_log',
    'trace_log_slow_query_watermark'
);
```

---

## 十、关键指标诊断阈值

| 指标 | 正常范围 | 需关注 | 严重 |
|------|---------|--------|------|
| MemStore 使用率 | < 70% | 70% ~ 85% | > 85% |
| Plan Cache 命中率 | > 90% | 70% ~ 90% | < 70% |
| KVCache 命中率 | > 95% | 90% ~ 95% | < 90% |
| 活跃连接占比 | < 50% | 50% ~ 80% | > 80% |
| 锁等待会话数 | < 5 | 5 ~ 20 | > 20 |
| 锁等待时长 | < 1s | 1s ~ 10s | > 10s |
| 长事务（>30s） | 0 | 1 ~ 5 | > 5 |
| 死锁频率 | 0 次/小时 | 1 ~ 5 次/小时 | > 5 次/小时 |
| 数据盘使用率 | < 70% | 70% ~ 85% | > 85% |
| IO 等待时间 | < 10ms | 10ms ~ 30ms | > 30ms |
| 全表扫描 SQL 占比 | < 10% | 10% ~ 30% | > 30% |
| CPU 并发度 | ≥ 2 | 1 | 0 |

---

## 十一、综合诊断结论与优化建议（参考）

### 11.1 瓶颈定位矩阵

| 现象 | 可能瓶颈 | 排查方向 |
|------|---------|---------|
| CPU 使用高 + 执行时间高 | CPU 瓶颈 | 优化 TOP SQL、检查并行度、评估租户资源规格 |
| IO 等待高 + 物理读高 | IO 瓶颈 | 优化索引、增大缓存、检查磁盘性能 |
| MemStore 使用率高 | 内存瓶颈 | 触发转储、扩容内存、优化写入频率 |
| 锁等待多 + 长事务多 | 并发/锁瓶颈 | 优化事务逻辑、缩短事务、调整隔离级别 |
| Plan Cache 命中率低 | 硬解析频繁 | 检查绑定变量使用、SQL 规范化 |
| 连接数高 + 活跃少 | 连接池配置不当 | 调整连接池大小、启用连接复用 |
| 网络等待高 | 网络瓶颈 | 检查节点间网络延迟、跨机房访问 |
| 全表扫描 SQL 多 | 索引缺失 | 分析慢查询 TABLE SCAN、评估建索引 |

### 11.2 巡检结论模板

```
=== OceanBase MySQL 租户综合性能诊断报告 ===
诊断时间: YYYY-MM-DD HH:MM:SS
分析范围: 最近 XX 分钟

--- 实例概览 ---
版本: X.X.X.X | 运行时长: XX 天 | 节点数: X
租户规格: X CPU / X GB 内存

--- 健康度评分 ---
[  ] 会话与连接: 正常/需关注/严重
[  ] SQL 负载:   正常/需关注/严重
[  ] 锁与等待:   正常/需关注/严重
[  ] 内存与缓存: 正常/需关注/严重
[  ] IO 与磁盘:  正常/需关注/严重
[  ] 配置参数:   正常/需关注/严重

--- 关键发现 ---
1. ...
2. ...

--- 优化建议 ---
1. ...
2. ...
```

---

## 异常处理
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- `gv$ob_sql_audit` 为空时，提示检查 `enable_sql_audit` 开关状态。
- `gv$lock_wait_stat` 为空时，提示当前无锁等待。
- `gv$ob_deadlock_event_history` 为空时，提示近期无死锁事件。
- `gv$memstore` 为空时，提示确认版本兼容性。
- 视图不存在时，提示确认版本兼容性（需 OceanBase 4.x MySQL 租户）。
- 本技能仅做只读查询，不执行任何 DDL/DML，单次执行耗时 ≤10s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出综合性能诊断报告，包含：
  - 实例概览（版本、运行时长、资源规格、关键参数）
  - 会话与连接统计（活跃/空闲分布、长事务告警）
  - TOP N SQL 分析（按多维度排序，含耗时分解、全表扫描检测）
  - 锁与等待分析（锁等待链、等待事件分布、死锁历史）
  - 内存与缓存分析（MemStore、Plan Cache、KVCache 命中率）
  - IO 与磁盘分析（IOPS、吞吐量、磁盘使用率）
  - 配置参数巡检（关键参数合理性检查）
  - 综合诊断结论与优化建议（参考，不执行）
- 标注租户模式为 MySQL 租户及诊断时间范围