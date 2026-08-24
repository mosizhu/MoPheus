---
name: "db-kingbase-lock-status-query"
description: "Kingbase锁与事务状态查询技能。核心能力：查询行锁等待、表级锁、死锁日志、事务隔离级别、长事务列表、锁超时配置、等待事件分析。适用场景：锁等待排查、死锁分析、事务状态监控、并发问题诊断。禁用场景：不修改隔离级别。"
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

# db-kingbase-lock-status-query

## 一、推理框架

```text
[用户请求]
    |
    +-- 查询锁等待? --> 执行 sys_locks 等待链分析
    +-- 查询死锁? --> 查询日志 / sys_stat_database deadlocks
    +-- 查询长事务? --> 执行 sys_stat_activity WHERE xact_start > threshold
    +-- 查询隔离级别? --> 执行 SHOW transaction_isolation
    +-- 锁超时配置查询? --> 执行 SHOW lock_timeout
    +-- 锁超时参数微调? --> 查询当前参数并给出建议
    +-- 死锁监控配置? --> 查询当前参数并给出建议
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- 锁问题排查优先查询sys_locks与sys_stat_activity关联视图
- 死锁分析结合sys_stat_database累计值与日志输出
- 本技能对所有参数仅做查询与建议，不执行 ALTER SYSTEM 等变更操作

## 二、参数查询与优化建议

本技能聚焦"锁与事务状态查询"，不执行任何参数变更（如 ALTER SYSTEM SET lock_timeout / log_lock_waits / deadlock_timeout）。对锁超时、死锁监控等参数仅查询当前值并给出优化建议，由 DBA 在变更窗口自行实施；并坚持"正确规避终止会话"的安全做法（不主动终止事务/会话）。

### 2.1 锁超时与死锁监控参数查询

```sql
-- 查询锁超时 / 死锁监控相关配置
SHOW lock_timeout;
SHOW deadlock_timeout;
SHOW log_lock_waits;

SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE '%lock%'
   OR name LIKE '%deadlock%'
   OR name LIKE '%timeout%'
ORDER BY name;
```

建议：
- 若频繁出现长时间锁等待，可酌情调小 lock_timeout（reload 生效）以快速失败而非无限等待；属变更操作，由 DBA 在变更窗口执行。
- 建议开启 log_lock_waits = on 以记录锁等待，便于死锁分析；deadlock_timeout 一般保持默认，确需调整时由 DBA 评估。

### 2.2 锁等待现场采集（查询，不终止）

```sql
-- 查询当前锁等待（granted = false）
SELECT count(*) AS waiting_locks
FROM sys_locks WHERE granted = false;

-- 查询阻塞链（谁阻塞了谁），仅用于诊断
SELECT blocked_locks.pid AS blocked_pid,
       blocking_locks.pid AS blocking_pid,
       blocked_activity.query AS blocked_query,
       blocking_activity.query AS blocking_query
FROM sys_locks blocked_locks
JOIN sys_locks blocking_locks
  ON blocked_locks.locktype = blocking_locks.locktype
 AND blocked_locks.relation IS NOT DISTINCT FROM blocking_locks.relation
 AND blocked_locks.pid != blocking_locks.pid
JOIN sys_stat_activity blocked_activity ON blocked_locks.pid = blocked_activity.pid
JOIN sys_stat_activity blocking_activity ON blocking_locks.pid = blocking_activity.pid
WHERE NOT blocked_locks.granted
ORDER BY blocked_activity.query_start;
```

安全做法：定位到阻塞源头后，优先从业务侧释放长事务/空闲事务；本技能不主动执行 sys_terminate_backend() 强制终止会话，确需终止时须由用户明确确认 pid 后单独执行。


## 三、查询/操作SQL章节

### 3.1 当前锁等待查询

```sql
-- 查询当前所有锁（含等待中）
SELECT l.locktype, l.database, l.relation, l.page, l.tuple,
       l.mode, l.granted,
       a.pid, a.usename, a.datname, a.state,
       left(a.query, 100) as query_preview
FROM sys_locks l
JOIN sys_stat_activity a ON l.pid = a.pid
WHERE l.granted = false
ORDER BY l.pid;

-- 查询锁等待链（谁阻塞了谁）
SELECT blocked_locks.pid AS blocked_pid,
       blocked_activity.usename AS blocked_user,
       blocking_locks.pid AS blocking_pid,
       blocking_activity.usename AS blocking_user,
       blocked_activity.query AS blocked_query,
       blocking_activity.query AS blocking_query,
       blocked_locks.mode AS blocked_mode,
       blocking_locks.mode AS blocking_mode,
       blocked_locks.locktype AS lock_type
FROM sys_locks blocked_locks
JOIN sys_stat_activity blocked_activity ON blocked_locks.pid = blocked_activity.pid
JOIN sys_locks blocking_locks ON blocked_locks.locktype = blocking_locks.locktype
    AND blocked_locks.database IS NOT DISTINCT FROM blocking_locks.database
    AND blocked_locks.relation IS NOT DISTINCT FROM blocking_locks.relation
    AND blocked_locks.page IS NOT DISTINCT FROM blocking_locks.page
    AND blocked_locks.tuple IS NOT DISTINCT FROM blocking_locks.tuple
    AND blocked_locks.virtualxid IS NOT DISTINCT FROM blocking_locks.virtualxid
    AND blocked_locks.transactionid IS NOT DISTINCT FROM blocking_locks.transactionid
    AND blocked_locks.classid IS NOT DISTINCT FROM blocking_locks.classid
    AND blocked_locks.objid IS NOT DISTINCT FROM blocking_locks.objid
    AND blocked_locks.objsubid IS NOT DISTINCT FROM blocking_locks.objsubid
    AND blocked_locks.pid != blocking_locks.pid
JOIN sys_stat_activity blocking_activity ON blocking_locks.pid = blocking_activity.pid
WHERE NOT blocked_locks.granted
ORDER BY blocked_activity.query_start;
```

### 3.2 表级锁查询

```sql
-- 查询表级锁详情
SELECT l.locktype, l.relation, c.relname, l.mode, l.granted,
       a.pid, a.usename, a.datname, a.state,
       current_timestamp - a.query_start as query_duration
FROM sys_locks l
JOIN sys_class c ON l.relation = c.oid
JOIN sys_stat_activity a ON l.pid = a.pid
WHERE l.locktype = 'relation'
ORDER BY c.relname, l.granted;

-- 查询被锁定的表和阻塞会话
SELECT c.relname, l.mode, l.granted,
       a.pid, a.usename, left(a.query, 100) as query_preview
FROM sys_locks l
JOIN sys_class c ON l.relation = c.oid
JOIN sys_stat_activity a ON l.pid = a.pid
WHERE c.relkind = 'r'
ORDER BY c.relname, l.granted;
```

### 3.3 死锁与锁超时查询

```sql
-- 查询各数据库累计死锁次数
SELECT datname, deadlocks, stats_reset
FROM sys_stat_database
WHERE datname IS NOT NULL
ORDER BY deadlocks DESC;

-- 查询锁超时配置
SHOW lock_timeout;
SHOW deadlock_timeout;
SHOW log_lock_waits;

-- 查询事务隔离级别配置
SHOW default_transaction_isolation;

-- 查询当前会话隔离级别
SHOW transaction_isolation;
```

### 3.4 长事务与未提交事务查询

```sql
-- 查询所有活跃事务及持续时间
SELECT pid, usename, datname, state,
       xact_start, query_start,
       current_timestamp - xact_start as xact_duration,
       current_timestamp - query_start as query_duration,
       left(query, 150) as query_preview
FROM sys_stat_activity
WHERE xact_start IS NOT NULL
  AND state != 'idle'
ORDER BY xact_start;

-- 查询超过10分钟的长事务
SELECT pid, usename, datname, state,
       current_timestamp - xact_start as xact_duration,
       left(query, 150) as query_preview
FROM sys_stat_activity
WHERE xact_start IS NOT NULL
  AND current_timestamp - xact_start > interval '10 minutes'
ORDER BY xact_start;

-- 查询未提交事务（可能持有锁）
SELECT pid, usename, datname,
       current_timestamp - xact_start as xact_duration,
       current_timestamp - state_change as idle_duration,
       left(query, 150) as query_preview
FROM sys_stat_activity
WHERE state = 'idle in transaction'
ORDER BY xact_start;
```

### 3.5 等待事件与锁关联分析

```sql
-- 查询正在等待锁的会话及其等待事件
SELECT a.pid, a.usename, a.datname, a.state,
       a.wait_event_type, a.wait_event,
       l.locktype, l.mode, l.granted,
       current_timestamp - a.query_start as waiting_duration,
       left(a.query, 150) as query_preview
FROM sys_stat_activity a
JOIN sys_locks l ON a.pid = l.pid
WHERE a.wait_event_type = 'Lock'
  AND l.granted = false
ORDER BY a.query_start;

-- 查询所有非空闲等待事件
SELECT wait_event_type, wait_event, count(*) as cnt,
       string_agg(distinct datname, ', ') as databases
FROM sys_stat_activity
WHERE wait_event_type IS NOT NULL
GROUP BY wait_event_type, wait_event
ORDER BY cnt DESC;
```

### 3.6 锁与事务配置基线查询

```sql
-- 查询所有与锁相关参数
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE '%lock%'
   OR name LIKE '%deadlock%'
   OR name LIKE '%timeout%'
ORDER BY name;

-- 查询事务相关参数
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name IN ('max_prepared_transactions', 'commit_delay', 'commit_siblings')
ORDER BY name;
```

## 六、推理总结

本技能聚焦Kingbase锁与事务状态查询。核心覆盖维度：
- 锁等待链：通过sys_locks关联sys_stat_activity定位阻塞关系
- 表级锁：relation级锁的mode与granted状态
- 死锁统计：sys_stat_database.deadlocks累计值与日志分析
- 长事务：xact_start超阈值的事务列表
- 等待事件：wait_event_type = 'Lock'的会话分析

本技能严格为"锁与事务状态查询"定位能力：
- 锁超时、死锁监控等参数仅查询当前值并给出优化建议，不执行 ALTER SYSTEM 等变更。
- 坚持"正确规避终止会话"：不主动执行 sys_terminate_backend()；确需终止时须用户明确确认 pid 后单独执行。

禁止修改事务隔离级别、禁止无确认终止事务、禁止执行VACUUM FULL等重维护操作。
