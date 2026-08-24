---
name: "db-kingbase-agent-diagnose"
description: "Kingbase智能诊断推理技能。核心能力：诊断链推理引擎（连接风暴/CPU高/IO高/复制延迟/慢查询/死锁）、症状到根因的映射分析、排查方向建议、结果格式化输出。适用场景：综合故障诊断、根因分析、诊断链推理、排查方向建议。禁用场景：不执行任何直接数据库操作、不修改任何配置、不调度其他技能、仅作为诊断推理层。"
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
  - name: "symptom"
    type: "string"
    required: false
    default: ""
    desc: "故障症状描述（如：连接数暴增/CPU高/复制延迟/慢查询/死锁）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 智能诊断推理技能

> 本技能为纯诊断推理层。它根据症状进行根因推理、给出排查方向与优化建议，不发起任何数据库调用、不修改任何配置、不调度其他技能。

---

## 一、诊断链推理引擎

### 1.1 症状-根因映射表

| 症状 | 可能根因 | 排查方向（建议） |
|------|---------|----------------------|
| 连接数满 | max_connections不足/空闲连接不释放 | 查连接使用率→按状态统计→分析空闲事务 |
| CPU高 | 慢查询/不良执行计划/索引缺失 | 查活跃查询→慢查询分析→EXPLAIN分析 |
| IO高 | 全表扫描/检查点频繁/死行膨胀 | 查IO统计→全表扫描检测→Buffer缓存命中率 |
| 复制延迟 | 网络/备库性能/大事务/DDL | 查复制延迟→备库等待事件→主库大事务 |
| 慢查询 | 索引缺失/统计信息过时/参数不当 | 查慢查询→EXPLAIN→索引建议 |
| 死锁 | 事务冲突/锁顺序不一致 | 查死锁日志→锁等待分析→应用优化建议 |
| 内存不足 | shared_buffers过大/连接缓冲过高 | 查配置→查活跃查询内存使用 |
| 空间不足 | 数据增长/膨胀/日志堆积 | 查库大小→表膨胀→日志堆积 |

### 1.2 诊断链：连接风暴

```
连接数异常
    |
    v
[步骤1] 查询连接使用率（用户自行执行）
    SELECT count(*) AS threads_connected,
           (SELECT setting::int FROM sys_settings WHERE name = 'max_connections') AS max_connections,
           ROUND(count(*)::numeric / (SELECT setting::int FROM sys_settings WHERE name = 'max_connections') * 100, 2) AS connection_usage_pct
    FROM sys_stat_activity;
    |
    +-- > 80% → [步骤2] 按状态统计连接
    |       |
    |       +-- 大量idle → 连接池未关闭/空闲事务
    |       |       → 排查方向：建议应用侧优化连接池、排查未提交事务；
    |       |         提示评估 idle_in_transaction_session_timeout 参数调整
    |       +-- 大量active → 慢查询堆积
    |       |       → 排查方向：结合慢查询诊断链定位长SQL
    |       +-- 特定IP突增 → 攻击或应用bug
    |               → 排查方向：定位来源IP，必要时由运维在防火墙侧处置
    |
    +-- < 80% → 监控周期性波动
```

### 1.3 诊断链：CPU高

```
CPU使用率异常
    |
    v
[步骤1] 查看当前活跃查询（用户自行执行）
    SELECT pid, usename, datname, state, query,
           ROUND(EXTRACT(EPOCH FROM (now() - query_start))) AS query_duration_sec
    FROM sys_stat_activity WHERE state = 'active' AND query_start IS NOT NULL;
    |
    v
[步骤2] 查找长时间运行的查询
    SELECT pid, usename, datname, query,
           ROUND(EXTRACT(EPOCH FROM (now() - query_start))) AS query_duration_sec
    FROM sys_stat_activity
    WHERE state = 'active' AND now() - query_start > interval '60 seconds';
    |
    v
[步骤3] sys_stat_statements 分析 TOP SQL
    SELECT query, calls, ROUND(total_exec_time::numeric, 2) AS total_time_ms,
           ROUND(mean_exec_time::numeric, 2) AS avg_time_ms
    FROM sys_stat_statements
    ORDER BY total_exec_time DESC LIMIT 10;
    |
    v
[结论]
    - 单条SQL CPU高 → 建议EXPLAIN分析、检查索引
    - 大量小SQL → 建议检查应用层逻辑、连接风暴
    - 排序/哈希 → 建议评估 work_mem
```

### 1.4 诊断链：IO高

```
IO使用率异常
    |
    v
[步骤1] 检查全表扫描情况
    SELECT relname, seq_scan, seq_tup_read, idx_scan,
           CASE WHEN seq_scan > 0 AND idx_scan = 0 THEN '高风险：无索引'
                WHEN seq_scan > idx_scan * 10 THEN '中风险：索引低效'
                ELSE '正常' END AS risk_level
    FROM sys_stat_user_tables
    WHERE n_live_tup > 10000
    ORDER BY seq_tup_read DESC LIMIT 20;
    |
    v
[步骤2] 检查 Buffer 命中率
    SELECT datname, blks_hit, blks_read,
           ROUND(blks_hit::numeric / NULLIF(blks_hit + blks_read, 0) * 100, 2) AS cache_hit_pct
    FROM sys_stat_database
    WHERE datname NOT IN ('template0', 'template1');
    |
    v
[步骤3] 检查 Checkpoint 频率
    SELECT checkpoints_timed, checkpoints_req,
           buffers_checkpoint, buffers_clean, buffers_backend
    FROM sys_stat_bgwriter;
    |
    v
[结论]
    - 全表扫描多 → 建议添加索引
    - 命中率低 → 建议评估 shared_buffers
    - checkpoint频繁 → 建议评估 max_wal_size
```

### 1.5 诊断链：复制延迟

```
复制延迟告警
    |
    v
[步骤1] 主库查看复制状态（用户自行执行）
    SELECT client_addr, state,
           sys_wal_lsn_diff(sent_lsn, replay_lsn) AS replay_lag_bytes
    FROM sys_stat_replication;
    |
    +-- 字节延迟大、时间延迟小 → 网络/大事务
    +-- 字节延迟小、时间延迟大 → 备库性能/锁等待
    +-- 持续增大 → 网络故障/备库挂起
    |
    v
[步骤2] 备库查看接收状态
    SELECT status, last_msg_send_time, last_msg_receipt_time,
           latest_end_lsn, latest_end_time
    FROM sys_stat_wal_receiver;
    |
    v
[结论]
    - 网络问题 → 建议检查网络带宽、延迟
    - 大事务 → 建议拆小事务、避免大表DDL
    - 备库性能 → 建议检查备库资源、锁等待
```

### 1.6 诊断链：慢查询

```
慢查询频发
    |
    v
[步骤1] sys_stat_statements TOP 20
    SELECT queryid, LEFT(query, 100) AS query_preview,
           calls, total_exec_time, mean_exec_time,
           shared_blks_hit, shared_blks_read
    FROM sys_stat_statements
    ORDER BY total_exec_time DESC LIMIT 20;
    |
    v
[步骤2] 分析单条SQL执行计划
    EXPLAIN (ANALYZE, BUFFERS) <SQL语句>;
    |
    v
[步骤3] 检查相关表索引
    SELECT schemaname, tablename, indexname, indexdef
    FROM sys_indexes
    WHERE tablename = '<表名>';
    |
    v
[结论]
    - 全表扫描 → 建议添加索引
    - 排序消耗高 → 建议索引优化或增大work_mem
    - 行数估算偏差大 → 建议ANALYZE更新统计信息
```

### 1.7 诊断链：死锁

```
死锁告警
    |
    v
[步骤1] 查看死锁统计
    SELECT datname, deadlocks
    FROM sys_stat_database
    WHERE deadlocks > 0
    ORDER BY deadlocks DESC;
    |
    v
[步骤2] 查看当前锁等待
    SELECT blocked_locks.pid AS blocked_pid,
           blocked_activity.usename AS blocked_user,
           blocking_locks.pid AS blocking_pid,
           blocking_activity.usename AS blocking_user,
           LEFT(blocked_activity.query, 80) AS blocked_query,
           LEFT(blocking_activity.query, 80) AS blocking_query
    FROM sys_locks blocked_locks
    JOIN sys_stat_activity blocked_activity ON blocked_locks.pid = blocked_activity.pid
    JOIN sys_locks blocking_locks ON blocked_locks.locktype = blocking_locks.locktype
        AND blocked_locks.database IS NOT DISTINCT FROM blocking_locks.database
        AND blocked_locks.relation IS NOT DISTINCT FROM blocking_locks.relation
        AND blocked_locks.page IS NOT DISTINCT FROM blocking_locks.page
        AND blocked_locks.tuple IS NOT DISTINCT FROM blocking_locks.tuple
        AND blocking_locks.granted = true
    WHERE NOT blocked_locks.granted;
    |
    v
[结论]
    - 锁顺序不一致 → 建议应用层统一事务内操作顺序
    - 长事务持有锁 → 建议拆小事务、及时提交
    - 全表扫描加锁 → 建议添加索引减少锁范围
```

---

## 二、诊断阈值参考配置

```python
# 诊断阈值配置（仅供参考，实际环境需调整）
diagnostic_thresholds = {
    "connection_storm": {
        "connection_usage_warning": 80,   # %
        "connection_usage_critical": 95,  # %
        "sleep_connection_timeout": 600   # seconds
    },
    "cpu_high": {
        "cpu_usage_warning": 70,   # %
        "cpu_usage_critical": 90,  # %
        "slow_query_threshold": 2   # seconds
    },
    "io_high": {
        "disk_io_wait_warning": 20,   # %
        "disk_io_wait_critical": 40,  # %
        "cache_hit_ratio_warning": 95  # %
    },
    "replication_lag": {
        "lag_bytes_warning": 10485760,   # 10MB
        "lag_bytes_critical": 104857600, # 100MB
        "lag_seconds_warning": 10,       # seconds
        "lag_seconds_critical": 60       # seconds
    },
    "slow_query": {
        "long_query_sec": 1,        # 秒
        "total_time_warning": 300   # 总耗时秒
    },
    "deadlock": {
        "deadlock_per_hour_warning": 5,
        "lock_wait_critical_sec": 30
    }
}
```

> 注：以上阈值为通用参考值，具体环境应结合业务特点、SLA要求做调整。

---

## 三、常用诊断查询参考

以下查询供用户在其合规查询工具中执行，本技能不发起连接、不执行SQL：

```sql
-- 连接使用率
SELECT count(*) AS current_conn,
       (SELECT setting::int FROM sys_settings WHERE name = 'max_connections') AS max_connections,
       ROUND(count(*)::numeric / (SELECT setting::int FROM sys_settings WHERE name = 'max_connections') * 100, 2) AS connection_usage_pct
FROM sys_stat_activity;

-- 活跃查询
SELECT pid, usename, datname, state, LEFT(query, 100) AS query_preview,
       ROUND(EXTRACT(EPOCH FROM (now() - query_start))) AS query_duration_sec
FROM sys_stat_activity WHERE state = 'active' ORDER BY query_start;

-- 复制延迟
SELECT client_addr, state,
       sys_wal_lsn_diff(sent_lsn, replay_lsn) AS replay_lag_bytes
FROM sys_stat_replication;

-- 慢查询 TOP
SELECT query, calls, ROUND(mean_exec_time::numeric, 2) AS avg_time_ms
FROM sys_stat_statements ORDER BY mean_exec_time DESC LIMIT 10;

-- 死锁与锁等待
SELECT * FROM sys_locks WHERE NOT granted;
SELECT deadlocks FROM sys_stat_database;

-- Buffer命中率
SELECT datname,
       ROUND(blks_hit::numeric / NULLIF(blks_hit + blks_read, 0) * 100, 2) AS cache_hit_pct
FROM sys_stat_database
WHERE datname NOT IN ('template0', 'template1');
```

---

## 四、结果格式化输出

```python
def format_diagnosis_report(symptom, root_cause, evidence, suggestions, severity="medium"):
    """将诊断结果格式化为结构化报告（仅字符串处理，不发起数据库调用）。"""
    severity_map = {
        "critical": "【高危】",
        "high": "【高】",
        "medium": "【中】",
        "low": "【低】"
    }
    sev_label = severity_map.get(severity, "【中】")

    report = f"""
=== Kingbase 智能诊断报告 ===
症状: {symptom}
严重程度: {sev_label}
可能根因: {root_cause}
参考依据:
{chr(10).join(['  - ' + e for e in evidence])}
排查建议:
{chr(10).join(['  - ' + s for s in suggestions])}
注意: 以上诊断基于通用知识库，具体处置请结合实际环境由DBA确认。
"""
    return report
```

---

## 五、安全风险认知（仅提示，不执行）

| 风险操作 | 风险等级 | 本技能处置 |
|---------|---------|-----------|
| DROP DATABASE / DROP TABLE | 极高 | 不执行，提示由运维按变更流程处置 |
| DELETE/UPDATE 无WHERE | 极高 | 不执行，提示先SELECT确认影响范围 |
| TRUNCATE TABLE | 高 | 不执行 |
| ALTER TABLE 大表 | 高 | 不执行，提示评估并发重建索引影响 |
| sys_terminate_backend | 高 | 不执行，提示排查方向 |
| 修改核心配置参数 | 高 | 不执行，提示由DBA评估后变更 |

> 任何实际变更/处置均由用户在各自合规的查询或变更工具中完成，本技能仅提供推理与建议。

---

## 六、版本兼容性说明（V8R6 vs V9）

Kingbase V8R6 与 V9 版本在系统视图和函数上存在差异，诊断推理时请注意：

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_statements 列名 | total_time / mean_time | total_exec_time / mean_exec_time | V9重命名了时间相关列 |
| sys_stat_statements 列名 | stddev_time | stddev_exec_time | V9重命名了标准差列 |
| sys_stat_wal 视图 | 不存在 | 存在 | V9新增WAL统计视图 |
| sys_stat_wal_receiver 列 | 部分列不同 | 列名更丰富 | V9扩充了接收端统计列 |
| sys_stat_bgwriter 列 | 基础列 | 新增checkpoint时间统计 | V9增强了后台写入统计 |

**适配策略**：
- 诊断查询中涉及 sys_stat_statements 的SQL需根据版本选择时间列名
- V8R6 使用 total_time / mean_time / stddev_time
- V9 使用 total_exec_time / mean_exec_time / stddev_exec_time
- 复制延迟诊断需注意 sys_stat_wal_receiver 列名差异
- IO诊断中 sys_stat_bgwriter 两版本基本兼容，V9列更丰富
- 建议诊断前先确认目标实例版本，避免因视图差异导致查询失败

**版本检测SQL**（供用户在查询工具中执行）：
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

## 七、能力边界声明

- 本技能为**纯诊断推理层**，不发起任何数据库连接、不执行任何SQL、不修改任何配置
- 本技能**不调度其他技能**，所有诊断建议均输出给用户，由用户自行决定后续操作
- 本技能**无执行模式切换**，始终为只读诊断模式
- 诊断结果基于通用知识库，仅供参考，具体处置请由DBA结合实际环境确认
- 单次推理耗时≤3s，无第三方依赖、无外部资源引用、无常驻逻辑、不轮询

> **适用场景**: 连接风暴/CPU高/IO高/复制延迟/慢查询/死锁的综合故障诊断、根因分析、诊断链推理与排查方向建议
