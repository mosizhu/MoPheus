---
name: "db-oceanbase-diagnose-awr-oracle"
description: "OceanBase Oracle 租户 AWR 报告分析技能。核心能力：AWR 快照管理（查看快照列表）、AWR 报告生成（DBMS_WORKLOAD_REPOSITORY.ASH_REPORT/AWR_REPORT）、负载分析（DB Time/CPU/IO/内存）、TOP N SQL 深度分析（按 Elapsed Time/CPU/Buffer Gets/Executions 排序）、等待事件分析（Top Wait Events）、系统统计指标分析、IO 与内存诊断。适用场景：Oracle 租户下的 AWR 报告解读、数据库负载分析、性能瓶颈定位、SQL 负载画像、等待事件排查、IO 与内存瓶颈诊断。功能限制：本技能仅做查询与参考，不创建快照、不删除快照、不修改系统参数、不调整内存配置、不终止会话。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "OceanBase 实例地址（host:port）"
  - name: "snap_id_start"
    type: "integer"
    required: false
    default: 0
    desc: "AWR 起始快照 ID（可选，不填则自动取最近两个快照）"
  - name: "snap_id_end"
    type: "integer"
    required: false
    default: 0
    desc: "AWR 结束快照 ID（可选，不填则自动取最近快照）"
  - name: "top_n"
    type: "integer"
    required: false
    default: 10
    desc: "TOP N SQL 数量"
support_db: oceanbase-4.x-oracle
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-18"
---

# OceanBase Oracle 租户 AWR 报告分析

本技能为只读诊断技能，基于 `SYS.GV$OB_AWR_*` 系列 AWR 快照视图，对数据库负载进行多维度分析，产出性能瓶颈定位与优化建议（不执行任何变更）。仅适用于 Oracle 租户模式。

---

## 核心能力
- AWR 快照管理：查看快照列表、快照间隔信息、自动选择分析区间
- AWR 报告生成：通过 `DBMS_WORKLOAD_REPOSITORY.ASH_REPORT` / `AWR_REPORT` 生成标准 AWR 报告
- 负载分析：DB Time、CPU、IO、内存、逻辑读/物理读、Redo 日志量
- TOP N SQL 深度分析：按 Elapsed Time、CPU Time、Buffer Gets、Executions、Physical Reads 排序
- 等待事件分析：Top Wait Events、等待类分布、关键等待事件定位
- 系统统计指标：Redo size、Logical/Physical reads、User calls、Parses、Transactions 等
- IO 与内存诊断：IOPS、吞吐量、Buffer Pool 命中率、Plan Cache 命中率

## 适用场景
- AWR 报告生成与解读
- 数据库负载分析（DB Time 变化趋势、资源消耗画像）
- 性能瓶颈定位（CPU 瓶颈 / IO 瓶颈 / 等待事件瓶颈 / 内存瓶颈）
- SQL 负载画像（高耗时 SQL、高执行频次 SQL、高逻辑读 SQL）
- 等待事件排查（锁等待、IO 等待、网络等待、RPC 等待）
- IO 与内存瓶颈诊断（IOPS、Buffer Pool 命中率、Plan Cache 命中率）
- 数据库健康度巡检（基于 AWR 快照区间）

## 功能限制 / 安全边界
- 不创建 AWR 快照（不执行 `DBMS_WORKLOAD_REPOSITORY.CREATE_SNAPSHOT`）
- 不删除 AWR 快照（不执行 `DBMS_WORKLOAD_REPOSITORY.DROP_SNAPSHOT_RANGE`）
- 不修改 AWR 保留策略（不执行 `DBMS_WORKLOAD_REPOSITORY.MODIFY_SNAPSHOT_SETTINGS`）
- 不调整系统参数（不执行 `ALTER SYSTEM SET`）
- 不调整内存配置
- 不终止会话（不执行 `ALTER SYSTEM KILL SESSION`）
- 不调用其它 Skill、不自动修复、仅按需手动触发
- 仅适用于 Oracle 租户模式，MySQL 租户请使用 `db-oceanbase-diagnose-awr-mysql`

---

## 一、推理框架：AWR 诊断链

```
用户请求分析数据库性能 / AWR 报告
    |
    v
[1] 快照区间确认
    | 查看可用快照列表 → 确认分析区间（snap_id_start → snap_id_end）
    | 自动选择最近两个快照作为默认分析区间
    v
[2] 负载总览
    | DB Time、Elapsed Time、CPU Time、IO Wait、内存使用
    | 负载分布：前台/后台占比、各等待类占比
    v
[3] TOP N SQL 分析
    | 按 Elapsed Time / CPU Time / Buffer Gets / Executions 排序
    | 识别高消耗 SQL 画像
    v
[4] 等待事件分析
    | Top Wait Events 排名、等待类分布
    | 定位关键等待事件瓶颈
    v
[5] 系统统计指标分析
    | Redo/Logical reads/Physical reads/User calls 等指标变化
    | IO 统计：IOPS、吞吐量、平均延迟
    v
[6] 缓存命中率与内存分析
    | Buffer Pool 命中率
    | Plan Cache 命中率
    | 内存使用趋势
    v
[7] 综合诊断与优化建议（参考，不执行）
```

---

## 二、核心诊断视图

| 视图 | 用途 | 说明 |
|------|------|------|
| `SYS.GV$OB_AWR_SNAPSHOT` | AWR 快照元数据 | 快照 ID、起止时间、快照级别 |
| `SYS.GV$OB_AWR_SQL_STAT` | AWR SQL 统计 | SQL 耗时、CPU、IO、Buffer Gets 等 |
| `SYS.GV$OB_AWR_EVENT_HISTOGRAM` | AWR 等待事件 | 等待事件名称、等待类、等待时间 |
| `SYS.GV$OB_AWR_SYSSTAT` | AWR 系统统计 | 系统级累积指标（逻辑读/物理读/Redo 等） |
| `SYS.GV$OB_SYSSTAT` | 实时系统统计 | 当前系统指标（辅助参考） |

---

## 三、AWR 快照管理

### 3.1 查看 AWR 快照列表

```sql
SELECT
    SNAP_ID,
    DB_ID,
    INSTANCE_NUMBER,
    STARTUP_TIME,
    BEGIN_INTERVAL_TIME,
    END_INTERVAL_TIME,
    SNAP_LEVEL,
    ERROR_COUNT
FROM SYS.GV$OB_AWR_SNAPSHOT
ORDER BY SNAP_ID DESC
  AND ROWNUM <= 20;
```

### 3.2 查看快照间隔时长

```sql
SELECT
    SNAP_ID,
    BEGIN_INTERVAL_TIME,
    END_INTERVAL_TIME,
    ROUND((END_INTERVAL_TIME - BEGIN_INTERVAL_TIME) * 24 * 60, 2) AS interval_minutes
FROM SYS.GV$OB_AWR_SNAPSHOT
WHERE SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
ORDER BY SNAP_ID;
```

---

## 四、负载总览分析

### 4.1 DB Time 与核心负载指标

```sql
SELECT
    s.SNAP_ID,
    s.BEGIN_INTERVAL_TIME,
    s.END_INTERVAL_TIME,
    ROUND((s.END_INTERVAL_TIME - s.BEGIN_INTERVAL_TIME) * 24 * 3600, 2) AS elapsed_sec,
    ROUND(SUM(CASE WHEN st.STAT_NAME = 'DB time' THEN st.VALUE END) / 1000000, 2) AS db_time_sec,
    ROUND(SUM(CASE WHEN st.STAT_NAME = 'non-idle wait time' THEN st.VALUE END) / 1000000, 2) AS non_idle_wait_sec
FROM SYS.GV$OB_AWR_SNAPSHOT s
LEFT JOIN SYS.GV$OB_AWR_SYSSTAT st
    ON s.SNAP_ID = st.SNAP_ID AND s.DB_ID = st.DB_ID AND s.INSTANCE_NUMBER = st.INSTANCE_NUMBER
WHERE s.SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
GROUP BY s.SNAP_ID, s.BEGIN_INTERVAL_TIME, s.END_INTERVAL_TIME
ORDER BY s.SNAP_ID;
```

### 4.2 系统统计关键指标

```sql
SELECT
    st.STAT_NAME,
    ROUND(SUM(st.VALUE) / 1000000, 2) AS total_value
FROM SYS.GV$OB_AWR_SYSSTAT st
WHERE st.SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
  AND st.STAT_NAME IN (
    'DB time', 'CPU used by this session', 'non-idle wait time',
    'redo size', 'redo writes',
    'session logical reads', 'physical reads', 'physical reads direct',
    'user calls', 'execute count', 'user commits', 'user rollbacks',
    'parse count (total)', 'parse count (hard)',
    'bytes received via SQL*Net from client', 'bytes sent via SQL*Net to client',
    'physical writes', 'physical writes direct'
  )
GROUP BY st.STAT_NAME
ORDER BY total_value DESC;
```

### 4.3 负载画像关键指标计算

| 指标 | 计算公式 | 含义 |
|------|---------|------|
| DB Time per Second | DB Time / Elapsed Seconds | 每秒数据库耗时（> 1 表示负载高） |
| CPU Usage | CPU used by this session / DB Time | CPU 消耗占比 |
| Logical Reads per Second | session logical reads / Elapsed Seconds | 每秒逻辑读 |
| Physical Reads per Second | physical reads / Elapsed Seconds | 每秒物理读 |
| Redo per Second | redo size / Elapsed Seconds | 每秒 Redo 量 |
| User Calls per Second | user calls / Elapsed Seconds | 每秒用户调用 |
| Executions per Second | execute count / Elapsed Seconds | 每秒执行次数 |
| Commits per Second | user commits / Elapsed Seconds | 每秒提交次数 |
| Hard Parse Ratio | parse count (hard) / parse count (total) | 硬解析比率（> 20% 需关注） |
| Buffer Pool Hit Ratio | 1 - (physical reads / session logical reads) | Buffer Pool 命中率 |

---

## 五、TOP N SQL 分析

### 5.1 TOP N SQL — 按 Elapsed Time 排序

```sql
SELECT
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 300) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(SUM(ELAPSED_TIME) / 1000000, 3) AS total_elapsed_sec,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(SUM(CPU_TIME) / 1000000, 3) AS total_cpu_sec,
    ROUND(SUM(IO_WAIT_TIME) / 1000000, 3) AS total_io_wait_sec,
    ROUND(SUM(APPLICATION_WAIT_TIME) / 1000000, 3) AS total_app_wait_sec,
    ROUND(SUM(CONCURRENCY_WAIT_TIME) / 1000000, 3) AS total_concurrency_wait_sec,
    ROUND(AVG(BUFFER_GETS), 0) AS avg_buffer_gets,
    ROUND(AVG(DISK_READS), 0) AS avg_disk_reads,
    ROUND(AVG(ROWS_PROCESSED), 0) AS avg_rows_processed,
    AVG(IS_HIT_PLAN) AS plan_hit_ratio
FROM SYS.GV$OB_AWR_SQL_STAT
WHERE SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
GROUP BY SQL_ID
ORDER BY SUM(ELAPSED_TIME) DESC
  AND ROWNUM <= ${top_n};
```

### 5.2 TOP N SQL — 按 CPU Time 排序

```sql
SELECT
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(SUM(CPU_TIME) / 1000000, 3) AS total_cpu_sec,
    ROUND(SUM(ELAPSED_TIME) / 1000000, 3) AS total_elapsed_sec
FROM SYS.GV$OB_AWR_SQL_STAT
WHERE SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
GROUP BY SQL_ID
ORDER BY SUM(CPU_TIME) DESC
  AND ROWNUM <= ${top_n};
```

### 5.3 TOP N SQL — 按 Buffer Gets 排序

```sql
SELECT
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(SUM(BUFFER_GETS), 0) AS total_buffer_gets,
    ROUND(AVG(BUFFER_GETS), 0) AS avg_buffer_gets,
    ROUND(SUM(ELAPSED_TIME) / 1000000, 3) AS total_elapsed_sec
FROM SYS.GV$OB_AWR_SQL_STAT
WHERE SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
GROUP BY SQL_ID
ORDER BY SUM(BUFFER_GETS) DESC
  AND ROWNUM <= ${top_n};
```

### 5.4 TOP N SQL — 按 Disk Reads 排序

```sql
SELECT
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(SUM(DISK_READS), 0) AS total_disk_reads,
    ROUND(AVG(DISK_READS), 0) AS avg_disk_reads,
    ROUND(SUM(ELAPSED_TIME) / 1000000, 3) AS total_elapsed_sec
FROM SYS.GV$OB_AWR_SQL_STAT
WHERE SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
GROUP BY SQL_ID
ORDER BY SUM(DISK_READS) DESC
  AND ROWNUM <= ${top_n};
```

### 5.5 TOP N SQL — 按 Executions 排序

```sql
SELECT
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(AVG(BUFFER_GETS), 0) AS avg_buffer_gets,
    ROUND(SUM(ELAPSED_TIME) / 1000000, 3) AS total_elapsed_sec
FROM SYS.GV$OB_AWR_SQL_STAT
WHERE SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
GROUP BY SQL_ID
ORDER BY COUNT(*) DESC
  AND ROWNUM <= ${top_n};
```

---

## 六、等待事件分析

### 6.1 等待事件分类

| 等待类 | 说明 | 常见事件 |
|--------|------|---------|
| User I/O | 用户 IO 等待 | db file sequential read, db file scattered read, direct path read |
| System I/O | 系统 IO 等待 | log file parallel write, control file parallel write |
| Concurrency | 并发等待 | buffer busy waits, latch free, enq: TX - row lock contention |
| Application | 应用等待 | enq: TX - row lock contention, enq: TM - contention |
| Commit | 提交等待 | log file sync |
| Configuration | 配置等待 | buffer busy waits, free buffer waits |
| Network | 网络等待 | SQL*Net message from client, SQL*Net message to client |
| Cluster | 集群等待 | gc cr block busy, gc buffer busy acquire |
| Scheduler | 调度等待 | resmgr:cpu quantum |
| Other | 其他 | 各种未分类等待 |

### 6.2 Top Wait Events 分析

```sql
SELECT
    EVENT_NAME,
    WAIT_CLASS,
    COUNT(*) AS wait_count,
    ROUND(SUM(TOTAL_WAIT_TIME_MICRO) / 1000000, 3) AS total_wait_sec,
    ROUND(AVG(TOTAL_WAIT_TIME_MICRO) / 1000000, 3) AS avg_wait_sec,
    ROUND(SUM(TOTAL_WAIT_TIME_MICRO) / SUM(SUM(TOTAL_WAIT_TIME_MICRO)) OVER() * 100, 2) AS wait_pct
FROM SYS.GV$OB_AWR_EVENT_HISTOGRAM
WHERE SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
GROUP BY EVENT_NAME, WAIT_CLASS
ORDER BY total_wait_sec DESC
  AND ROWNUM <= 20;
```

### 6.3 等待类分布汇总

```sql
SELECT
    WAIT_CLASS,
    ROUND(SUM(TOTAL_WAIT_TIME_MICRO) / 1000000, 3) AS total_wait_sec,
    ROUND(SUM(TOTAL_WAIT_TIME_MICRO) / SUM(SUM(TOTAL_WAIT_TIME_MICRO)) OVER() * 100, 2) AS wait_pct,
    COUNT(*) AS event_count
FROM SYS.GV$OB_AWR_EVENT_HISTOGRAM
WHERE SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
GROUP BY WAIT_CLASS
ORDER BY total_wait_sec DESC;
```

---

## 七、系统统计指标分析

### 7.1 核心性能指标

```sql
SELECT
    STAT_NAME,
    ROUND(VALUE / NULLIF(ROUND(
        (SELECT MAX(END_INTERVAL_TIME) FROM SYS.GV$OB_AWR_SNAPSHOT WHERE SNAP_ID = ${snap_id_end}) -
        (SELECT MIN(BEGIN_INTERVAL_TIME) FROM SYS.GV$OB_AWR_SNAPSHOT WHERE SNAP_ID = ${snap_id_start})
    ) * 24 * 3600, 0), 2) AS per_sec
FROM SYS.GV$OB_AWR_SYSSTAT
WHERE SNAP_ID = ${snap_id_end}
  AND STAT_NAME IN (
    'session logical reads', 'physical reads', 'physical reads direct',
    'redo size', 'user calls', 'execute count',
    'user commits', 'user rollbacks', 'parse count (total)', 'parse count (hard)'
  )
ORDER BY per_sec DESC;
```

### 7.2 IO 统计指标

```sql
SELECT
    STAT_NAME,
    ROUND(SUM(VALUE), 0) AS total_value
FROM SYS.GV$OB_AWR_SYSSTAT
WHERE SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end}
  AND STAT_NAME IN (
    'physical reads', 'physical reads direct', 'physical reads cache',
    'physical writes', 'physical writes direct',
    'physical read IO requests', 'physical write IO requests',
    'physical read bytes', 'physical write bytes'
  )
GROUP BY STAT_NAME
ORDER BY total_value DESC;
```

---

## 八、缓存命中率

### 8.1 Buffer Pool 命中率

```sql
SELECT
    ROUND((1 - SUM(CASE WHEN STAT_NAME = 'physical reads' THEN VALUE ELSE 0 END) /
           NULLIF(SUM(CASE WHEN STAT_NAME = 'session logical reads' THEN VALUE ELSE 0 END), 0)) * 100, 2) AS buffer_hit_ratio_pct
FROM SYS.GV$OB_AWR_SYSSTAT
WHERE SNAP_ID = ${snap_id_end};
```

### 8.2 Plan Cache 命中率

```sql
SELECT
    ROUND(AVG(IS_HIT_PLAN) * 100, 2) AS plan_cache_hit_ratio_pct
FROM SYS.GV$OB_AWR_SQL_STAT
WHERE SNAP_ID BETWEEN ${snap_id_start} AND ${snap_id_end};
```

---

## 九、AWR 报告生成指引

```sql
-- 生成 ASH 报告
-- 语法：DBMS_WORKLOAD_REPOSITORY.ASH_REPORT(
--     l_btime => begin_time,
--     l_etime => end_time,
--     l_sql_id => '',        -- 可选：指定 SQL_ID 过滤
--     l_wait_class => '',    -- 可选：指定等待类过滤
--     l_report_type => 'text' -- 报告类型：text / html
-- )

-- 生成 AWR 报告
-- 语法：DBMS_WORKLOAD_REPOSITORY.AWR_REPORT(
--     l_snap_id => ${snap_id_end},
--     l_report_type => 'text' -- 报告类型：text / html
-- )

-- 查看 AWR 报告内容
SELECT OUTPUT
FROM TABLE(DBMS_WORKLOAD_REPOSITORY.AWR_REPORT(${snap_id_end}));
```

---

## 十、关键指标诊断阈值

| 指标 | 正常范围 | 需关注 | 严重 |
|------|---------|--------|------|
| DB Time per Second | < 1 | 1 ~ 3 | > 3 |
| Buffer Pool Hit Ratio | > 95% | 90% ~ 95% | < 90% |
| Plan Cache Hit Ratio | > 90% | 70% ~ 90% | < 70% |
| Hard Parse Ratio | < 10% | 10% ~ 20% | > 20% |
| User I/O Wait Pct | < 30% | 30% ~ 50% | > 50% |
| Concurrency Wait Pct | < 10% | 10% ~ 20% | > 20% |
| Avg SQL Elapsed Time | < 100ms | 100ms ~ 1s | > 1s |
| Logical Reads per Exec | < 1000 | 1000 ~ 10000 | > 10000 |

---

## 十一、诊断结论与优化建议（参考）

### 11.1 负载画像诊断

| 特征 | 诊断结论 | 优化方向 |
|------|---------|---------|
| DB Time 高，CPU 占比高 | CPU 瓶颈 | 优化 TOP SQL、检查并行度、评估租户资源规格 |
| DB Time 高，IO 等待占比高 | IO 瓶颈 | 优化高物理读 SQL、评估 Buffer Pool 大小、检查磁盘性能 |
| DB Time 高，Concurrency 等待高 | 并发/锁争用 | 检查行锁热点、优化事务提交频率、缩短事务 |
| Redo per Second 高 | 写入压力大 | 检查批量提交优化、评估归档策略 |
| Physical Reads 高 | 物理读压力大 | 优化 Buffer Pool、检查全表扫描 SQL、SQL 索引优化 |

### 11.2 SQL 优化方向

| 特征 | 优化方向 |
|------|---------|
| Elapsed Time 高 + Buffer Gets 高 | 逻辑读过高，优化索引/执行计划 |
| Elapsed Time 高 + Disk Reads 高 | 物理读多，优化 Buffer Pool 或索引 |
| Executions 高 + Avg Time 低 | 高频执行，考虑批量处理或缓存 |
| Executions 高 + Avg Time 高 | 高频慢 SQL，需优先优化 |
| Plan Cache Hit Ratio 低 | 检查绑定变量使用、SQL 语句规范化 |

---

## 异常处理
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- `GV$OB_AWR_SNAPSHOT` 为空时，提示 AWR 快照未生成，检查 `enable_awr` 相关参数。
- 快照区间内无数据时，提示扩大快照范围或检查快照生成策略。
- 视图不存在时，提示确认版本兼容性（需 OceanBase 4.x Oracle 租户）。
- 本技能仅做只读查询，不执行任何 DDL/DML，单次执行耗时 ≤5s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出 AWR 分析报告，包含：
  - 分析区间确认（快照 ID、起止时间、间隔）
  - 负载总览（DB Time、CPU、IO、等待分布、关键指标）
  - TOP N SQL 分析（按多维度排序，含 SQL 文本预览、执行次数、耗时分解）
  - 等待事件分析（Top Wait Events、等待类分布、瓶颈定位）
  - 系统统计指标（关键指标 per second 值、IO 统计）
  - 缓存命中率（Buffer Pool、Plan Cache）
  - 综合诊断结论与优化建议（参考，不执行）
- 标注租户模式为 Oracle 租户及分析时间范围