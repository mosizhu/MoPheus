---
name: "db-kingbase-deadlock-deepdive"
description: "Kingbase死锁根因深挖技能。核心能力：解析死锁日志、分析锁顺序与行锁持有等待关系、定位回滚选择逻辑、给出复现步骤与预防建议。适用场景：发生死锁后根因分析、高频死锁预防性排查、并发冲突诊断。禁用场景：不连接数据库执行变更、不终止事务/连接、不修改隔离级别与锁参数。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "deadlog_log"
    type: "string"
    required: false
    default: ""
    desc: "死锁日志文本（可选，从日志中粘贴）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 死锁根因深挖

> 解析Kingbase死锁日志，推演事务加锁顺序与行锁持有等待关系，定位回滚选择逻辑，给出复现步骤与预防建议。仅做日志解析与推理，不连接数据库执行变更。

---

## 一、死锁诊断推理框架

```
死锁事件发生
        |
    收集死锁日志
    /           \
  有完整日志     无完整日志
  |             |
解析等待环     查询当前锁等待
  |             |
识别死锁环       分析锁等待链
  |             |
定位回滚事务   推演潜在死锁
  |             |
确定锁类型     识别加锁顺序冲突
  |             |
分析加锁顺序   给出预防建议
  |
输出根因+复现+预防
```

### 1.1 死锁日志关键要素

| 日志要素 | 含义 | 分析价值 |
|----------|------|----------|
| Process A waits for ShareLock on txn X | 行锁等待 | 确定等待关系 |
| blocked by Process B | 阻塞进程 | 确定等待环 |
| tuple (0,N) in relation "table" | 行位置 | 确定冲突行 |
| CONTEXT: while updating | 操作类型 | 确定加锁操作 |
| Detail: Process ... waits for | 详细等待 | 确定锁类型 |

---

## 二、锁等待环分析查询

```sql
-- 查询当前锁等待关系（死锁发生时使用）
SELECT
    blocked.pid AS blocked_pid,
    blocked.usename AS blocked_user,
    blocked.application_name AS blocked_app,
    left(blocked.query, 200) AS blocked_query,
    blocking.pid AS blocking_pid,
    blocking.usename AS blocking_user,
    blocking.application_name AS blocking_app,
    left(blocking.query, 200) AS blocking_query,
    now() - blocked.query_start AS blocked_duration
FROM sys_stat_activity blocked
JOIN sys_stat_activity blocking
  ON blocking.pid = ANY(sys_blocking_pids(blocked.pid))
WHERE blocked.pid <> sys_backend_pid()
ORDER BY blocked_duration DESC;

-- 查询锁等待链（递归遍历阻塞关系）
WITH RECURSIVE lock_chain AS (
    SELECT
        pid AS blocked_pid,
        sys_blocking_pids(pid) AS blocking_pids,
        1 AS chain_depth
    FROM sys_stat_activity
    WHERE wait_event_type = 'Lock'
      AND pid <> sys_backend_pid()

    UNION ALL

    SELECT
        bc.blocking_pids[i] AS blocked_pid,
        sys_blocking_pids(bc.blocking_pids[i]) AS blocking_pids,
        bc.chain_depth + 1
    FROM lock_chain bc
    JOIN LATERAL generate_subscripts(bc.blocking_pids, 1) AS i ON true
    WHERE bc.chain_depth < 10
)
SELECT DISTINCT
    blocked_pid,
    blocking_pids,
    chain_depth
FROM lock_chain
ORDER BY chain_depth, blocked_pid;
```

---

## 三、行锁持有与等待详情

```sql
-- 查询行级锁等待（基于sys_locks）
SELECT
    l.pid,
    a.usename,
    a.application_name,
    l.locktype,
    l.mode,
    l.granted,
    l.relation::regclass AS locked_relation,
    l.page,
    l.tuple,
    l.virtualxid,
    l.transactionid,
    a.state,
    left(a.query, 300) AS query_text,
    now() - a.query_start AS wait_duration
FROM sys_locks l
JOIN sys_stat_activity a ON l.pid = a.pid
WHERE l.locktype IN ('transactionid', 'tuple')
  AND l.granted = false
  AND a.pid <> sys_backend_pid()
ORDER BY wait_duration DESC;

-- 查询持有行锁的事务
SELECT
    l.pid,
    a.usename,
    a.application_name,
    a.xact_start,
    now() - a.xact_start AS txn_duration,
    l.locktype,
    l.mode,
    l.relation::regclass AS locked_relation,
    l.transactionid,
    left(a.query, 200) AS query_text
FROM sys_locks l
JOIN sys_stat_activity a ON l.pid = a.pid
WHERE l.locktype = 'transactionid'
  AND l.granted = true
  AND a.pid <> sys_backend_pid()
ORDER BY txn_duration DESC;
```

---

## 四、死锁日志解析方法

```sql
-- 查询死锁相关配置
SELECT
    name, setting, unit, context, short_desc
FROM sys_settings
WHERE name IN ('deadlock_timeout', 'log_lock_waits', 'log_min_messages')
ORDER BY name;

-- 查询是否有事务正在等待（可能即将触发死锁检测）
SELECT
    pid,
    usename,
    application_name,
    wait_event_type,
    wait_event,
    state,
    xact_start,
    now() - xact_start AS txn_duration,
    now() - state_change AS wait_duration,
    left(query, 300) AS query_text
FROM sys_stat_activity
WHERE wait_event_type = 'Lock'
  AND pid <> sys_backend_pid()
ORDER BY wait_duration DESC;
```

### 死锁日志典型格式

```
ERROR:  deadlock detected
DETAIL:  Process 12345 waits for ShareLock on transaction 67890, blocked by process 12346.
         Process 12346 waits for ShareLock on transaction 67891, blocked by process 12345.
         HINT:  See server log for query details.
         CONTEXT:  while updating tuple (0,1) in relation "orders"
```

### 日志解析要点

1. **识别等待环**：日志中"Process A waits for ... blocked by Process B"且"Process B waits for ... blocked by Process A"即构成死锁环
2. **定位回滚事务**：Kingbase选择等待环中后进入等待的事务中止
3. **确定锁类型**：
   - `ShareLock on transaction`：行锁等待（通过事务ID间接等待）
   - `tuple (0,N)`：具体行位置，N为行号
   - `relation "table_name"`：涉及的表
4. **分析加锁顺序**：通过query和CONTEXT判断每个事务在哪个表上加锁

---

## 五、死锁根因分析模板

### 场景1：交叉更新同一表不同行

```sql
-- 典型死锁场景：两个事务以不同顺序更新相同行
-- 事务1：先更新行A再更新行B
BEGIN;
UPDATE accounts SET balance = balance - 100 WHERE id = 1;  -- 锁定行1
-- 事务2: UPDATE accounts SET balance = balance - 50 WHERE id = 2;  -- 锁定行2
UPDATE accounts SET balance = balance + 100 WHERE id = 2;  -- 等待行2的锁
-- 事务2: UPDATE accounts SET balance = balance + 50 WHERE id = 1;  -- 等待行1的锁
-- 死锁！
COMMIT;

-- 预防方案：统一加锁顺序（总是按id升序更新）
```

### 场景2：INSERT ... ON CONFLICT并发

```sql
-- 典型死锁场景：多个会话并发执行UPSERT到同一表
-- 会话1: INSERT INTO orders(id, status) VALUES(1, 'new') ON CONFLICT(id) DO UPDATE SET status='new';
-- 会话2: INSERT INTO orders(id, status) VALUES(1, 'new') ON CONFLICT(id) DO UPDATE SET status='new';
-- 在某些隔离级别下可能死锁

-- 预防方案：
-- 1. 使用 advisory lock 序列化对相同key的操作
-- 2. 调整事务隔离级别
-- 3. 减小事务粒度
```

---

## 六、预防建议

1. **统一加锁顺序**：所有事务按相同顺序访问表和行（如按主键升序）
2. **缩短事务持续时间**：尽快提交事务，减少锁持有时间
3. **使用合适隔离级别**：Read Committed比Serializable死锁概率低
4. **使用advisory locks**：对业务逻辑锁使用sys_advisory_lock
5. **添加重试机制**：应用层捕获死锁错误并自动重试
6. **监控deadlock_timeout**：确保合理设置，过短增加CPU开销，过长延迟检测
7. **开启log_lock_waits**：记录锁等待日志用于事后分析

---

## 七、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-deadlock-deepdive:
- "死锁" / "deadlock" / "锁冲突" / "锁等待"
- "死锁日志" / "ORA-60" / "deadlock detected"
- "加锁顺序" / "行锁等待" / "事务回滚"
- "死锁复现" / "死锁预防" / "并发冲突"
```
