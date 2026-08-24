# MySQL 告警规则配置

## 能力简介
本技能针对数据库指标生成告警规则（指标/阈值/分级/通知/静默）并轻量应用：输出 Prometheus 告警规则 YAML、写入规则文件并重载，或登记到监控元数据表，内置回滚。本技能为可控轻量变更，自包含、单一职责。

## 适用场景
- 为连接使用率 / 复制延迟 / Buffer Pool 命中率 / 慢查询 / 磁盘空间等指标配置或调整告警

## 触发话术
- "给连接使用率配置一个 85% 严重的告警"
- "复制延迟超过 300 秒要告警"
- "维护窗口给这台实例加个静默"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| metric | string | 是 | | 告警指标：connection_usage/replication_lag/buffer_pool_hit/slow_queries/disk_space |
| threshold | string | 是 | | 告警阈值（如：连接使用率85 / 复制延迟300 / 命中率95） |

## 输出示例
```
指标: connection_usage, 阈值: 警告70 / 严重85
━━━━━━━━━━━━━━━
生成规则(写入 mysql_alert.yml):
  - alert: MySQLConnectionUsageWarning  expr: ... > 70  severity: warning
  - alert: MySQLConnectionUsageCritical expr: ... > 85  severity: critical
应用: 备份原文件 → 写入 → curl -X POST .../-/reload
回滚: 恢复 mysql_alert.yml.bak 并重载
注意: 变更前备份原规则，支持回滚
```

## 安全边界
- 本技能安全等级为 modify（tags: db-ops），仅轻量应用告警规则，可控可回滚。
- 变更前备份原规则文件。

## 禁用场景
- 不修改被监控实例本身参数
- 不删除历史告警记录
- 不调整复制拓扑

## 版本记录
- v1.0.0（2026-07-24）：新建。按出厂标准化落地，单一职责「告警规则配置」（modify/db-ops），生成指标/阈值/分级/通知/静默规则并轻量应用，内置回滚。
