---
name: "db-mysql-emergency-plan"
description: "MySQL故障应急止血预案技能（只读方案）。核心能力：根据故障症状输出止血决策树与命令——KILL异常会话、限流、连接打满熔断、磁盘满应急清理、切换流量等，并给出处置步骤与回滚/复核要点。适用场景：生产故障应急止血前的预案生成（连接打满/CPU高/IO高/磁盘满/复制中断/慢查询堆积/死锁/内存不足）。禁用场景：不直接执行KILL等破坏性操作、不自动清理活跃Binlog、不修改核心参数；仅输出命令与步骤，由运维在授权后人工执行。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "故障MySQL实例地址（host:port）"
  - name: "symptom"
    type: "string"
    required: true
    default: ""
    desc: "故障症状（如：连接打满/CPU高/IO高/磁盘满/复制中断/慢查询/死锁/内存不足）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 故障应急止血预案

> 根据故障症状输出止血决策树与命令（KILL异常会话/限流/连接打满熔断/磁盘满应急/切换流量）。本技能为 query 级方案，仅输出命令与步骤，不直接执行。自包含。

## 核心能力
- 单一职责：故障应急止血预案生成（决策树 + 命令 + 步骤）。

## 适用场景
- 生产故障应急止血前的预案生成：连接打满、CPU高、IO高、磁盘满、复制中断、慢查询堆积、死锁、内存不足。

## 禁用场景 / 安全边界
- 不直接执行 KILL 等破坏性操作、不自动清理活跃 Binlog、不修改核心参数（innodb_buffer_pool_size 等）。
- 仅输出命令与步骤，由运维在授权后人工执行；单次生成耗时 ≤3s。

## 止血决策树

```
输入症状 symptom
    |
    +-- 连接打满 ──→ ① 查来源分布 ② 生成KILL异常空闲会话命令 ③ 连接打满熔断（临时限流/调大max_connections参考）④ 应用侧限流
    +-- CPU高 ────→ ① 找出消耗CPU的TOP SQL会话 ② 生成KILL命令 ③ 临时限流 ④ 优化TOP SQL
    +-- IO高 ────→ ① 找出大查询/全表扫描会话 ② 生成KILL命令 ③ 限流写入 ④ 检查checkpoint
    +-- 磁盘满 ────→ ① 定位大文件 ② 应急清理临时文件/过期slow log（不碰Binlog）③ 谨慎评估PURGE过期Binlog ④ 扩容/切换流量
    +-- 复制中断 ──→ ① 查IO/SQL线程错误 ② 评估跳过/重启复制线程(谨慎) ③ 切换读流量到主库 ④ 修复后追平
    +-- 慢查询堆积 → ① 找出慢SQL会话 ② 生成KILL命令 ③ 限流 ④ 加索引评估(转index-design)
    +-- 死锁 ────→ ① 查阻塞者 ② 生成KILL阻塞会话命令 ③ 应用侧统一访问顺序
    +-- 内存不足 ──→ ① 降连接/限流 ② 评估关闭adaptive hash(参考) ③ 扩容
```

## 通用采集命令（输出，供人工执行）

```sql
-- 连接来源分布
SELECT SUBSTRING_INDEX(host,':',1) AS ip, COUNT(*) c
FROM information_schema.processlist WHERE id != CONNECTION_ID() GROUP BY ip ORDER BY c DESC;

-- 异常空闲连接（生成KILL）
SELECT CONCAT('KILL ', id, ';') AS kill_cmd
FROM information_schema.processlist
WHERE command='Sleep' AND time > 600 AND user != 'system user';

-- 消耗资源的TOP会话
SELECT id, user, host, time, state, LEFT(info,120) AS sql_prev
FROM information_schema.processlist
WHERE command != 'Sleep' ORDER BY time DESC LIMIT 20;

-- 阻塞链路
SELECT r.trx_mysql_thread_id AS waiting, b.trx_mysql_thread_id AS blocking
FROM information_schema.innodb_trx r
JOIN information_schema.innodb_lock_waits w ON r.trx_id=w.requesting_trx_id
JOIN information_schema.innodb_trx b ON b.trx_id=w.blocking_trx_id;

-- 复制线程状态
SHOW REPLICA STATUS\G
```

## 各症状止血要点

| 症状 | 首要止血动作 | 关键命令（输出，不执行） | 复核 |
|------|------------|------------------------|------|
| 连接打满 | 杀异常空闲 + 限流 | `KILL <id>;`（由上方生成） | 观察 Threads_connected 回落 |
| CPU高 | 杀TOP SQL会话 | `KILL <id>;` | 观察 CPU 与活跃线程 |
| 磁盘满 | 清临时/过期日志，扩容 | `mv slow.log slow.log.bak; FLUSH SLOW LOGS;` | `df -h` 释放确认 |
| 复制中断 | 切读流量到主库 | 应用侧切换数据源 | `SHOW REPLICA STATUS` 追平 |

## 处置后复核与回滚
- 熔断/临时调大 max_connections 等参考命令执行后需记录原值，故障恢复后回滚。
- 磁盘满应急清理严禁触碰当前活跃日志与 Binlog；PURGE 需先确认备份完整。
- 切换流量后需在故障恢复并验证稳定后再切回。

## 异常处理
- 本技能仅生成方案，任何执行失败由运维在数据库侧处理；本技能不发起连接、不暴露原始报错栈。
