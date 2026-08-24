---


name: "db-dm-deadlock-deepdive"
description: "达梦死锁根因深挖技能。核心能力：解析达梦死锁日志（V$DEADLOCK）、推演事务加锁顺序与行锁/表锁持有等待关系、定位ITL等待与事务回滚选择逻辑、给出复现步骤与预防建议。适用场景：发生死锁后根因分析、高频死锁预防性排查、加锁顺序与隔离级别导致的并发冲突诊断。禁用场景：仅做日志解析与推理、产出根因与预防建议，不连接数据库执行变更、不KILL事务/连接、不修改隔离级别与锁参数。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦实例地址（host:port），用于上下文与日志采集"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 死锁根因深挖

> 本技能解析死锁日志、推演加锁顺序与锁等待关系，定位根因并给出复现与预防建议，仅做分析、不执行任何变更。

## 核心能力
- 解析 V$DEADLOCK 死锁日志中事务的持有/等待锁
- 推演加锁顺序与行锁/表锁持有等待关系
- 定位 ITL（Interested Transaction List）等待与事务回滚选择逻辑
- 给出复现步骤与预防建议

## 适用场景
- 发生死锁后的根因分析
- 高频死锁的预防性排查
- 加锁顺序 / 隔离级别导致的并发冲突诊断

## 禁用场景
- 仅做日志解析与推理、产出根因与预防建议
- 不连接数据库执行变更、不 KILL 事务/连接
- 不修改隔离级别与锁参数
- 不调用其他 Skill、仅按需手动触发

## 一、采集死锁日志

```sql
-- 查看最近死锁记录
SELECT * FROM V$DEADLOCK;

-- 查看锁等待当前状态
SELECT * FROM V$LOCK WHERE BLOCKED = 1;

-- 查看事务信息
SELECT TRX_ID, SESS_ID, STATUS, START_TIME
  FROM V$TRX
 WHERE TRX_ID IN (
    SELECT TRX_ID FROM V$LOCK WHERE BLOCKED = 1
    UNION
    SELECT WAIT_TRX_ID FROM V$LOCK WHERE BLOCKED = 1
 );

-- 查看相关会话的SQL
SELECT SESS_ID, SQL_TEXT, STATE, CREATE_TIME
  FROM V$SESSIONS
 WHERE SESS_ID IN (
    SELECT SESS_ID FROM V$TRX
    WHERE TRX_ID IN (SELECT TRX_ID FROM V$LOCK WHERE BLOCKED = 1)
 );
```

## 二、死锁日志结构解读

```
达梦死锁日志结构:
━━━━━━━━━━━━━━━━━━
DEADLOCK DETECTED
━━━━━━━━━━━━━━━━━━
Transaction 1: TRX_ID=xxxx
    Holds lock: TABLE=<table>, ROWID=<rowid>, MODE=<S|X>
    Waits for lock: TABLE=<table>, ROWID=<rowid>, MODE=<S|X>
Transaction 2: TRX_ID=yyyy
    Holds lock: TABLE=<table>, ROWID=<rowid>, MODE=<S|X>
    Waits for lock: TABLE=<table>, ROWID=<rowid>, MODE=<S|X>
Rollback Transaction: TRX_ID=xxxx  -- 被回滚的事务
```

## 三、加锁推演方法

```
1. 提取事务1、事务2各自执行的SQL与加锁对象。
2. 按达梦隔离级别推演加锁类型：
   - 读已提交(RC)：行锁，等值命中加记录锁
   - 可串行化(RR)：行锁+间隙锁（范围查询时）
   - INSERT/UPDATE/DELETE：加排他锁(X)
   - SELECT FOR UPDATE：加排他锁(X)
3. 画出资源依赖环：
   事务1 持有 A 等待 B
   事务2 持有 B 等待 A   → 成环即死锁
4. 判定回滚对象（通常回滚代价较小的事务 → 被回滚）。
5. 检查ITL等待：高并发更新同一数据块时ITL槽不足可导致死锁。
```

## 四、常见死锁模式与预防

| 模式 | 成因 | 预防 |
|------|------|------|
| 双向更新 | 事务A更新行1等行2，事务B更新行2等行1 | 统一访问顺序（按主键排序后更新） |
| ITL等待 | 高并发更新同一数据块，ITL槽不足 | 增大INITRANS/MAXTRANS参数 |
| 唯一键冲突 | 并发插入相同唯一键 | 使用序列(SEQUENCE)避免冲突 |
| 外键级联 | 父表与子表交叉更新 | 先更新父表再更新子表 |
| 索引缺失 | 全表扫描加大量锁 | 补索引降低锁粒度 |
| 锁升级 | 大量行锁升级为表锁 | 缩小事务范围、分批提交 |

## 五、复现与预防建议输出

- 复现步骤：按日志中的SQL与加锁顺序，构造并发两个会话重放。
- 预防建议：
  1. 统一更新顺序（按主键排序后加锁更新）
  2. 收敛事务范围、缩短事务持有时间
  3. 高并发热点块：增大INITRANS参数
  4. 补齐缺失索引降低锁粒度
  5. 业务允许时降低隔离级别

## 输出格式

```
=== 达梦死锁根因分析 ===
死锁事务:
  事务1 (TRX_ID=xxxx): UPDATE t_account SET balance=balance-100 WHERE id=1 → 持有行1锁, 等待行2锁
  事务2 (TRX_ID=yyyy): UPDATE t_account SET balance=balance+100 WHERE id=2 → 持有行2锁, 等待行1锁
━━━━━━━━━━━━━━━━━━
依赖环: 事务1 → 行1 → 事务2 → 行2 → 事务1 (成环)
回滚对象: 事务1 (改动行数较少)
根因: 双向更新未统一加锁顺序
━━━━━━━━━━━━━━━━━━
预防: 按主键排序后统一更新顺序，缩短事务持有时间
复现: 会话1执行UPDATE id=1后UPDATE id=2; 会话2执行UPDATE id=2后UPDATE id=1
```

## 异常处理
- 无死锁日志时提示等待下次发生或检查V$LOCK当前阻塞。
- 日志解析异常返回结构化提示，不暴露底层异常栈。
- 仅做分析，单次执行耗时 ≤3s。
