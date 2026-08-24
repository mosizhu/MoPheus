---
name: "db-kingbase-emergency-plan"
description: "Kingbase故障应急止血预案技能（只读方案）。核心能力：根据故障症状输出止血决策树与命令——pg_terminate_backend异常会话、限流、连接打满熔断、磁盘满应急清理、流复制切换流量等。适用场景：生产故障应急止血前的预案生成（连接打满/CPU高/IO高/磁盘满/WAL堆积/复制中断/慢SQL堆积/死锁/内存不足）。禁用场景：不直接执行pg_terminate_backend等破坏性操作、不自动清理WAL、不修改核心参数；仅输出命令与步骤，由运维在授权后人工执行。"
version: "v1.0.0"
tags:
  - "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "故障Kingbase实例地址（host:port）"
  - name: "symptom"
    type: "string"
    required: true
    default: ""
    desc: "故障症状（如：连接打满/CPU高/IO高/磁盘满/WAL堆积/复制中断/慢SQL/死锁/内存不足）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-14
---

# Kingbase 故障应急止血预案

> 根据故障症状输出止血决策树与命令。本技能为 query 级方案，仅输出命令与步骤，不直接执行。自包含。

## 核心能力
- 单一职责：故障应急止血预案生成（决策树 + 命令 + 步骤）。

## 适用场景
- 生产故障应急止血前的预案生成：连接打满、CPU高、IO高、磁盘满、WAL堆积、复制中断、慢SQL堆积、死锁、内存不足。

## 禁用场景 / 安全边界
- 不直接执行 pg_terminate_backend 等破坏性操作、不自动清理WAL、不修改核心参数。
- 仅输出命令与步骤，由运维在授权后人工执行；单次生成耗时 ≤3s。

## 止血决策树

```
输入症状 symptom
    |
    +-- 连接打满 ──→ ① 查来源分布 ② 生成pg_terminate_backend命令 ③ 调整max_connections参考 ④ 应用侧限流
    +-- CPU高 ────→ ① 找出消耗CPU的TOP SQL会话 ② 生成终止命令 ③ 限流 ④ 优化TOP SQL
    +-- IO高 ────→ ① 找出大IO查询会话 ② 生成终止命令 ③ 限流写入 ④ 检查checkpoint
    +-- 磁盘满 ────→ ① 定位大表/大WAL ② 应急VACUUM/清理临时文件 ③ 清理旧WAL ④ 扩容
    +-- WAL堆积 ──→ ① 查复制槽 ② 清理失效复制槽 ③ 检查wal_keep_size ④ 扩容
    +-- 复制中断 ──→ ① 查WAL发送/接收状态 ② 评估重启复制 ③ 切读流量到主库 ④ 修复后追平
    +-- 慢SQL堆积 → ① 找出慢SQL会话 ② 生成终止命令 ③ 限流 ④ 加索引评估
    +-- 死锁 ────→ ① 查阻塞者 ② 生成终止阻塞会话命令 ③ 应用侧统一访问顺序
    +-- 内存不足 ──→ ① 降会话/限流 ② 评估调整shared_buffers/work_mem ③ 扩容
```

## 通用采集命令（输出，供人工执行）

```sql
-- 会话来源分布
SELECT client_addr, application_name, count(*) c
FROM sys_stat_activity WHERE datname IS NOT NULL
GROUP BY client_addr, application_name ORDER BY c DESC;

-- 异常空闲会话（生成终止命令）
SELECT 'SELECT pg_terminate_backend(' || pid || ');' AS kill_cmd
FROM sys_stat_activity WHERE state='idle' AND now()-state_change > interval '600 seconds';

-- 消耗资源的TOP会话
SELECT pid, usename, application_name, state, query_start, left(query, 100) AS query_preview
FROM sys_stat_activity WHERE state='active' ORDER BY query_start;

-- 阻塞链路
SELECT blocked.pid AS waiting, blocking.pid AS blocking,
       blocked.query AS waiting_query, blocking.query AS blocking_query
FROM sys_stat_activity blocked
JOIN sys_stat_activity blocking ON blocking.pid = ANY(pg_blocking_pids(blocked.pid));

-- 复制状态（含repmgr）
SELECT application_name, state, sync_state,
       sys_wal_lsn_diff(sent_lsn, replay_lsn) AS lag_bytes
FROM sys_stat_replication;
```

## 各症状止血要点

| 症状 | 首要止血动作 | 关键命令（输出，不执行） | 复核 |
|------|------------|------------------------|------|
| 连接打满 | 终止异常空闲 + 限流 | `SELECT pg_terminate_backend(<pid>);` | 观察 sys_stat_activity 连接数回落 |
| CPU高 | 终止TOP SQL会话 | `SELECT pg_terminate_backend(<pid>);` | 观察 CPU 与活跃会话 |
| 磁盘满 | VACUUM/清理临时文件 | `VACUUM (FULL, ANALYZE) <table>;` | 查磁盘空间释放 |
| WAL堆积 | 清理失效复制槽 | `SELECT pg_drop_replication_slot('<slot>');` | 查 sys_replication_slots |
| 复制中断 | 切读流量到主库 | 应用侧切换数据源 | 查 sys_stat_replication 追平 |

## 处置后复核与回滚
- pg_terminate_backend后需确认相关事务回滚完成。
- WAL清理严禁删除当前活跃WAL段；复制槽清理需确认备库不再需要。
- VACUUM FULL会锁表，需在维护窗口执行。
- repmgr切换需通过repmgr命令操作，确认集群状态。
- 切换流量后需在故障恢复并验证稳定后再切回。

## 异常处理
- 本技能仅生成方案，不发起连接、不暴露原始报错栈。
