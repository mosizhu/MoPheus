# MySQL Binlog 保留与清理统一管理

## 能力简介
本技能统一管理 MySQL Binlog 保留与清理：评估保留策略（binlog_expire_logs_seconds/expire_logs_days）、调整自动过期策略（SET PERSIST）、在确认备份完整且不涉及活跃 Binlog 前提下谨慎 PURGE 指定时间之前的日志，内置回滚。本技能为可控轻量变更，自包含、单一职责。

## 适用场景
- Binlog 空间治理
- 保留周期调整
- 过期日志清理

## 触发话术
- "Binlog 占了我 200G，帮我治理一下"
- "把 Binlog 保留改成 7 天"
- "清理 7 天前的 Binlog"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| expire_days | integer | 是 | 7 | Binlog自动保留天数（用于调整 binlog_expire_logs_seconds） |

## 输出示例
```
expire_days: 7
━━━━━━━━━━━━━━━
评估: 当前 binlog_expire_logs_seconds=86400(1天)，Binlog 列表 120 个
调整: SET PERSIST binlog_expire_logs_seconds=604800
谨慎PURGE(确认备份完整+从库已应用):
  PURGE BINARY LOGS BEFORE DATE(NOW() - INTERVAL 7 DAY);
回滚: SET PERSIST binlog_expire_logs_seconds=<原值>
红线: 严禁清理当前活跃 Binlog
```

## 安全边界
- 本技能安全等级为 modify（tags: db-ops），仅限低风险参数调整与谨慎 PURGE，可控可回滚。
- 变更前记录原过期值。

## 禁用场景
- 不自动清理活跃 Binlog
- 不删除当前正在写入的 Binlog 文件
- 不修改 log_bin 开关

## 版本记录
- v1.0.0（2026-07-24）：新建。按出厂标准化落地，单一职责「Binlog 保留与清理统一管理」（modify/db-ops），expire 策略评估+调整，谨慎 PURGE，不自动清理活跃 Binlog，内置回滚。
