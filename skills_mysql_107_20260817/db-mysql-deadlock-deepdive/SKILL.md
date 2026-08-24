---
name: "db-mysql-deadlock-deepdive"
description: "MySQL 死锁根因深挖技能。核心能力：解析 SHOW ENGINE INNODB STATUS 中的 LATEST DETECTED DEADLOCK、推演事务加锁顺序与 next-key/间隙锁持有等待关系、定位回滚选择逻辑、给出复现步骤与预防建议。适用场景：发生死锁后根因分析、高频死锁预防性排查、加锁顺序与隔离级别导致的并发冲突诊断。禁用场景：本技能仅做日志解析与推理、产出根因与预防建议，不连接数据库执行变更、不 KILL 事务/连接、不修改隔离级别与锁参数。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL 实例地址（host:port），用于上下文与日志采集"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 死锁根因深挖

本技能解析死锁日志、推演加锁顺序与锁等待关系，定位根因并给出复现与预防建议，仅做分析、不执行任何变更。

---

## 核心能力
- 解析 `LATEST DETECTED DEADLOCK` 中两个事务的持有/等待锁
- 推演加锁顺序与 next-key/间隙锁（gap lock）持有等待关系
- 定位 MySQL 回滚选择逻辑（通常回滚改动行数少的事务）
- 给出复现步骤与预防建议

## 适用场景
- 发生死锁后的根因分析
- 高频死锁的预防性排查
- 加锁顺序 / 隔离级别导致的并发冲突诊断

## 禁用场景 / 安全边界
- 仅做日志解析与推理、产出根因与预防建议
- 不连接数据库执行变更、不 KILL 事务/连接
- 不修改隔离级别与锁参数
- 不调用其它 Skill、仅按需手动触发

---

## 一、采集死锁日志

```sql
-- 最近一次死锁详情（核心来源）
SHOW ENGINE INNODB STATUS;

-- 持续记录所有死锁（排查高频死锁时开启，属配置类变更，建议由慢日志开关类技能处理）
-- SET GLOBAL innodb_print_all_deadlocks = ON;

-- MySQL 8.0+ 锁等待明细
SELECT * FROM performance_schema.data_lock_waits WHERE OBJECT_NAME IS NOT NULL;
```

## 二、死锁日志结构解读

```
LATEST DETECTED DEADLOCK
------------------------
*** (1) TRANSACTION:          -- 事务1
    HOLDS THE LOCK(S):        -- 持有锁（记录锁/间隙锁/next-key）
    WAITS FOR LOCK:           -- 等待的锁
*** (2) TRANSACTION:          -- 事务2
    HOLDS THE LOCK(S):
    WAITS FOR LOCK:
*** WE ROLL BACK TRANSACTION (1)   -- 被回滚的事务
```

## 三、加锁推演方法

```
1. 提取事务1、事务2各自执行的 SQL 与加锁对象。
2. 按 RR 隔离级别推演加锁类型：
   - 等值唯一索引命中      → 记录锁
   - 等值非唯一/范围查询   → next-key lock（记录锁 + 间隙锁）
   - 插入间隙              → 插入意向锁（与间隙锁冲突）
3. 画出资源依赖环：
   事务1 持有 A 等待 B
   事务2 持有 B 等待 A   → 成环即死锁
4. 判定回滚对象（通常事务1 改动行数少 → 被回滚）。
```

## 四、常见死锁模式与预防

| 模式 | 成因 | 预防 |
|------|------|------|
| 双向更新 | 事务A更新行1等行2，事务B更新行2等行1 | 统一访问顺序（按主键排序后更新） |
| 间隙锁冲突 | 范围查询 + 并发插入 | 缩小范围或降级为 READ COMMITTED |
| 唯一键冲突 | 并发插入相同唯一键 | INSERT IGNORE / ON DUPLICATE KEY UPDATE |
| 外键级联 | 父表与子表交叉更新 | 先更新父表再更新子表 |
| 索引缺失 | 全表扫描加大量锁 | 补索引（索引创建由索引设计专项技能负责）降低锁粒度 |

## 五、复现与预防建议输出

- 复现步骤：按日志中的 SQL 与加锁顺序，构造并发两个会话重放。
- 预防建议：统一更新顺序、收敛事务范围、降低隔离级别（业务允许时）、补齐索引、缩短事务持有时间。

---

## 异常处理
- 无死锁日志时提示先开启 `innodb_print_all_deadlocks` 或等待下次发生。
- 日志解析异常返回结构化提示，不暴露底层异常栈。
- 仅做分析，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
- 输出：事务1/2 持有与等待锁、依赖环图、回滚对象、根因结论、复现步骤、预防建议清单。
