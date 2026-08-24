---


name: "db-dm-emergency-plan"
description: "达梦数据库故障应急止血预案技能（只读方案）。核心能力：根据故障症状输出止血决策树与命令——KILL异常会话、限流、表空间满应急、归档满应急、数据守护切换等。适用场景：生产故障应急止血预案生成。禁用场景：不直接执行KILL等破坏性操作、不修改核心参数；仅输出命令与步骤，由运维人工执行。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "故障达梦实例地址"
  - name: "symptom"
    type: "string"
    required: true
    default: ""
    desc: "故障症状"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦数据库故障应急止血预案

> 根据故障症状输出止血决策树与命令。query 级方案，仅输出命令与步骤，不直接执行。自包含。

## 核心能力
- 单一职责：故障应急止血预案生成（决策树 + 命令 + 步骤）。

## 禁用场景
- 不直接执行KILL等破坏性操作、不修改核心参数。
- 仅输出命令与步骤，由运维人工执行；单次生成 ≤3s。

## 止血决策树

```
输入症状 symptom
    |
    +-- 连接打满 ──→ ① 查来源 ② 生成KILL命令 ③ 调整MAX_SESSIONS ④ 应用侧限流
    +-- CPU高 ────→ ① 找TOP SQL会话 ② 生成KILL命令 ③ 优化SQL
    +-- IO高 ────→ ① 找大IO操作 ② 生成KILL命令 ③ 检查检查点
    +-- 表空间满 ──→ ① 定位大表 ② 添加数据文件 ③ 清理临时段 ④ 扩容
    +-- 归档满 ────→ ① 检查归档空间 ② 清理过期归档 ③ 扩容
    +-- 主备断开 ──→ ① 查守护状态 ② 评估主备切换 ③ 切读流量到主库 ④ 修复后追平
    +-- 慢SQL堆积 → ① 找慢SQL会话 ② 生成KILL命令 ③ 加索引评估
    +-- 死锁 ────→ ① 查阻塞者 ② 生成KILL命令 ③ 统一访问顺序
    +-- 内存不足 ──→ ① 降会话 ② 评估调整MEMORY_POOL ③ 扩容
```

## 通用采集命令（输出，供人工执行）

```sql
-- 会话来源分布
SELECT CLNT_IP, COUNT(*) c FROM v$sessions WHERE CLNT_IP IS NOT NULL GROUP BY CLNT_IP ORDER BY c DESC;

-- 异常空闲会话
SELECT 'SP_CLOSE_SESSION(' || SESS_ID || ');' AS kill_cmd
FROM v$sessions WHERE STATE='IDLE' AND IDLE_TIME > 600;

-- TOP会话
SELECT SESS_ID, SQL_TEXT, STATE, CLNT_IP, CREATE_TIME
FROM v$sessions WHERE STATE='ACTIVE' ORDER BY CREATE_TIME;

-- 阻塞链路
SELECT * FROM v$lock WHERE BLOCKED=1;

-- 数据守护状态
SELECT * FROM v$dmwatcher;
```

## 各症状止血要点

| 症状 | 首要止血动作 | 关键命令（输出，不执行） | 复核 |
|------|------------|------------------------|------|
| 连接打满 | 杀异常空闲+限流 | `SP_CLOSE_SESSION(<sess_id>);` | 观察会话数回落 |
| CPU高 | 杀TOP SQL会话 | `SP_CLOSE_SESSION(<sess_id>);` | 观察CPU |
| 表空间满 | 添加数据文件 | `ALTER TABLESPACE <ts> ADD DATAFILE '<path>' SIZE 10240 AUTOEXTEND ON;` | 查表空间使用率 |
| 归档满 | 清理过期归档 | `SF_ARCHIVELOG_DELETE(...)` | 查归档空间 |
| 主备断开 | 切读流量到主库 | 应用侧切换数据源 | 查守护状态追平 |

## 处置后复核与回滚
- SP_CLOSE_SESSION后确认事务回滚完成。
- 归档清理严禁删除未备份的归档日志。
- 主备切换后需在恢复稳定后切回。

## 异常处理
- 本技能仅生成方案，不发起连接、不暴露报错栈。
