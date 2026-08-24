---
name: "db-mysql-binlog-manage"
description: "MySQL Binlog保留与清理统一管理技能（可控轻量变更）。核心能力：评估Binlog保留策略（binlog_expire_logs_seconds/expire_logs_days）、调整自动过期策略（SET PERSIST）、在确认备份完整且不涉及活跃Binlog前提下谨慎PURGE指定时间之前的日志。适用场景：Binlog空间治理、保留周期调整、过期日志清理。禁用场景：不自动清理活跃Binlog、不删除当前正在写入的Binlog文件、不修改log_bin开关；PURGE前必须确认备份完整，变更前记录原过期值以支持回滚。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "expire_days"
    type: "integer"
    required: true
    default: 7
    desc: "Binlog自动保留天数（用于调整 binlog_expire_logs_seconds，默认7天）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL Binlog 保留与清理统一管理

> 评估 Binlog 保留策略、调整自动过期（SET PERSIST）、在确认备份完整且不涉及活跃 Binlog 前提下谨慎 PURGE 过期日志。内置回滚。自包含。

## 核心能力
- 单一职责：Binlog 保留策略评估与谨慎清理（可控轻量变更）。

## 适用场景
- Binlog 空间治理、保留周期调整、过期日志清理。

## 禁用场景 / 安全边界
- 不自动清理活跃 Binlog、不删除当前正在写入的 Binlog 文件、不修改 log_bin 开关。
- PURGE 前必须确认备份完整；变更前记录原过期值以支持回滚；仅按需手动触发。

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 当前过期策略 | `SHOW VARIABLES LIKE 'binlog_expire_logs_seconds'` | 记录原值 |
| Binlog 列表 | `SHOW BINARY LOGS` | 确认最早/当前文件 |
| 备份完整 | 最近全备+连续 Binlog | 24h 内有备份 |
| 复制状态 | `SHOW REPLICA STATUS` | 从库已应用待清理Binlog |

## 保留策略评估与调整

```sql
-- 查看当前保留策略
SHOW VARIABLES LIKE 'binlog_expire_logs_seconds';   -- 8.0
SHOW VARIABLES LIKE 'expire_logs_days';             -- 5.7

-- 调整为 expire_days 天（8.0）
SET PERSIST binlog_expire_logs_seconds = 604800;     -- 示例：7天
-- 5.7: SET GLOBAL expire_logs_days = 7;

-- 验证
SHOW VARIABLES LIKE 'binlog_expire%';
SHOW BINARY LOGS;
```
**回滚**: `SET PERSIST binlog_expire_logs_seconds = <原值>;`

## 谨慎 PURGE（仅清理过期、非活跃 Binlog）

```sql
-- 先确认待清理范围（不执行删除）
SHOW BINARY LOGS;                 -- 记录最早文件与时间
SHOW MASTER STATUS;               -- 当前写入位置
SELECT @@binlog_expire_logs_seconds;

-- 确认从库已应用：待清理 Binlog 在从库 Exec_Master_Log_Pos 之前

-- 仅在确认备份完整、且非活跃 Binlog 时执行（谨慎）
-- PURGE BINARY LOGS BEFORE DATE(NOW() - INTERVAL 7 DAY);
-- PURGE BINARY LOGS TO 'mysql-bin.000120';   -- 清理指定文件之前（不含）
```

> 红线：严禁 PURGE 当前正在写入的 Binlog（SHOW MASTER STATUS 中的文件）；PURGE 不可逆，执行前必须双重确认备份与复制状态。

## 变更后验证
```sql
SHOW VARIABLES LIKE 'binlog_expire%';
SHOW BINARY LOGS;                 -- 确认剩余文件符合预期
SHOW MASTER STATUS;
```

## 异常处理
- 若从库尚未应用待清理 Binlog，拒绝 PURGE 并提示。
- 参数调整失败返回结构化错误，不暴露原始报错栈；已调整项按回滚方案恢复。
