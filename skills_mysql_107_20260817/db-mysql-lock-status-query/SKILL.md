---
name: "db-mysql-lock-status-query"
description: "MySQL锁与事务状态查询技能（只读，隔离级别/间隙锁权威）。核心能力：查询行锁等待、MDL锁等待、死锁日志、事务隔离级别、长事务列表、锁超时配置；作为隔离级别与间隙锁的权威技能（innodb-status-query 仅交叉引用本技能）。适用场景：锁等待排查、死锁分析、事务状态监控、并发问题诊断、隔离级别与间隙锁确认。禁用场景：不执行KILL事务或会话、不修改隔离级别、不修改锁超时参数（innodb_lock_wait_timeout）、不启用/关闭死锁监控、自包含、单一职责。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 锁与事务诊断

> 只读查询 MySQL 锁等待、MDL 锁、死锁、事务隔离级别、长事务与锁超时配置。本技能是「事务隔离级别 / 间隙锁」的权威技能，innodb-status-query 仅交叉引用本技能。本技能自包含。

## 核心能力
- 单一职责：锁与事务状态查询（含隔离级别与间隙锁权威说明）。

## 适用场景
- 锁等待排查、死锁分析、事务状态监控、并发问题诊断。
- 事务隔离级别与间隙锁行为确认。

## 禁用场景 / 安全边界
- 不执行 KILL 事务或会话、不修改事务隔离级别、不修改锁超时参数（innodb_lock_wait_timeout）。
- 不启用/关闭死锁监控（innodb_print_all_deadlocks）；仅按需手动触发，单次执行耗时 ≤3s。

## 推理框架：锁问题诊断链

```
应用报告锁等待超时?
    |
    +-- 是 → 查看 innodb_lock_waits
    |       +-- 有记录 → 分析阻塞者和被阻塞者
    |       |       +-- 阻塞者是长事务 → 建议拆分事务
    |       |       +-- 阻塞者是慢查询 → 优化查询
    |       |       +-- 频繁死锁 → 检查访问顺序
    |       +-- 无记录 → 可能是 MDL 锁 → 检查 metadata_locks
    |
    +-- 否 → 预防性检查（活跃事务数、锁等待超时设置）
```

## 当前锁等待

```sql
SELECT r.trx_id AS waiting_trx, r.trx_mysql_thread_id AS waiting_thread, r.trx_query AS waiting_query,
       b.trx_id AS blocking_trx, b.trx_mysql_thread_id AS blocking_thread, b.trx_query AS blocking_query
FROM information_schema.innodb_trx r
JOIN information_schema.innodb_lock_waits w ON r.trx_id = w.requesting_trx_id
JOIN information_schema.innodb_trx b ON b.trx_id = w.blocking_trx_id;
```

## MDL锁诊断

```sql
-- 等待中的 MDL 锁
SELECT OBJECT_SCHEMA, OBJECT_NAME, OBJECT_TYPE, LOCK_TYPE, LOCK_STATUS,
       THREAD_ID, PROCESSLIST_ID, PROCESSLIST_INFO
FROM performance_schema.metadata_locks
WHERE OBJECT_TYPE = 'TABLE' AND LOCK_STATUS = 'PENDING' ORDER BY OBJECT_NAME;

-- 持有中的 MDL 锁
SELECT OBJECT_SCHEMA, OBJECT_NAME, THREAD_ID, PROCESSLIST_ID, PROCESSLIST_INFO, LOCK_TYPE, LOCK_DURATION
FROM performance_schema.metadata_locks
WHERE OBJECT_TYPE = 'TABLE' AND OWNER_THREAD_ID IS NOT NULL AND LOCK_STATUS = 'GRANTED';
```

## 死锁分析

```sql
SHOW ENGINE INNODB STATUS;  -- 关注 LATEST DETECTED DEADLOCK
```

| 死锁模式 | 原因 | 规避建议 |
|---------|------|---------|
| 双向更新 | 事务A更新行1等行2，事务B反向 | 统一访问顺序 |
| 间隙锁冲突 | 范围查询+插入 | 缩小查询范围或改用 READ COMMITTED |
| 唯一键冲突 | 并发插入相同唯一键 | INSERT IGNORE / ON DUPLICATE KEY UPDATE |
| 外键检查 | 父表和子表并发更新 | 先更新父表再更新子表 |

## 事务状态

```sql
SELECT trx_id, trx_state, trx_started, TIMESTAMPDIFF(SECOND, trx_started, NOW()) AS trx_seconds,
       trx_mysql_thread_id, LEFT(trx_query, 100) AS query_preview
FROM information_schema.innodb_trx ORDER BY trx_started;
```

## 事务隔离级别与间隙锁（权威）

```sql
-- 查看当前隔离级别
SELECT @@transaction_isolation;
```

| 隔离级别 | 脏读 | 不可重复读 | 幻读 | 间隙锁 |
|---------|------|-----------|------|--------|
| READ UNCOMMITTED | 可能 | 可能 | 可能 | 无 |
| READ COMMITTED | 安全 | 可能 | 可能 | 无（仅行锁） |
| REPEATABLE READ（默认） | 安全 | 安全 | 可能 | 有（InnoDB默认） |
| SERIALIZABLE | 安全 | 安全 | 安全 | 有（全表锁） |

> 隔离级别变更影响全局事务行为，须业务充分评估后由运维在合规变更流程中处置；本技能仅查询与说明。

## 锁超时配置

```sql
SHOW VARIABLES LIKE 'innodb_lock_wait_timeout';
SHOW VARIABLES LIKE 'lock_wait_timeout';
```

## 异常处理
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败整体返回明确的连接错误信息，不输出数据库原始异常堆栈。
