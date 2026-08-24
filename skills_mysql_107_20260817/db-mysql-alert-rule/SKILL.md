---
name: "db-mysql-alert-rule"
description: "MySQL告警规则配置技能（可控轻量变更）。核心能力：针对数据库指标生成告警规则（指标/阈值/分级/通知/静默）并轻量应用——输出Prometheus告警规则YAML、写入规则文件并重载，或登记到监控元数据表。适用场景：为连接使用率/复制延迟/Buffer Pool命中率/慢查询/磁盘空间等指标配置或调整告警。禁用场景：不修改被监控实例本身参数、不删除历史告警记录、不调整复制拓扑；变更前备份原规则文件，支持回滚。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "metric"
    type: "string"
    required: true
    default: ""
    desc: "告警指标：connection_usage/replication_lag/buffer_pool_hit/slow_queries/disk_space"
  - name: "threshold"
    type: "string"
    required: true
    default: ""
    desc: "告警阈值（如：连接使用率85 / 复制延迟300 / 命中率95），具体单位随指标释义"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 告警规则配置

> 针对数据库指标生成告警规则（指标/阈值/分级/通知/静默）并轻量应用：输出 Prometheus 告警规则 YAML、写入规则文件并重载，或登记到监控元数据表。内置回滚。自包含。

## 核心能力
- 单一职责：告警规则配置生成与轻量应用（可控轻量变更）。

## 适用场景
- 为连接使用率 / 复制延迟 / Buffer Pool 命中率 / 慢查询 / 磁盘空间等指标配置或调整告警。

## 禁用场景 / 安全边界
- 不修改被监控实例本身参数、不删除历史告警记录、不调整复制拓扑。
- 变更前备份原规则文件，支持回滚；仅按需手动触发。

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 规则目录 | `ls /etc/prometheus/rules/` | 目录存在可写 |
| 原规则备份 | `cp mysql_alert.yml mysql_alert.yml.bak` | 备份成功 |
| 阈值合理性 | 与基线核对 | 不高于严重基线 |

## 指标 → 表达式/分级/通知映射

| metric | 表达式（PromQL） | 警告 | 严重 | 通知 |
|--------|-----------------|------|------|------|
| connection_usage | mysql_global_status_threads_connected / mysql_global_variables_max_connections *100 | 70 | 85 | 值班 |
| replication_lag | mysql_slave_status_seconds_behind_master | 60 | 300 | 值班+DBA |
| buffer_pool_hit | 100*(1 - reads/requests) | 95 | 90 | DBA |
| slow_queries | rate(mysql_global_status_slow_queries[5m]) | 10/分 | 50/分 | 值班 |
| disk_space | node_filesystem_avail_bytes{mountpath="/data"} | 20% | 10% | 值班 |

## 轻量应用：生成并写入告警规则

```yaml
# /etc/prometheus/rules/mysql_alert.yml（示例：连接使用率）
groups:
  - name: mysql_alerts
    rules:
      - alert: MySQLConnectionUsageWarning
        expr: mysql_global_status_threads_connected / mysql_global_variables_max_connections * 100 > 70
        for: 2m
        labels: { severity: warning }
        annotations:
          summary: "MySQL 连接使用率警告 ({{ $labels.instance }})"
      - alert: MySQLConnectionUsageCritical
        expr: mysql_global_status_threads_connected / mysql_global_variables_max_connections * 100 > 85
        for: 1m
        labels: { severity: critical }
        annotations:
          summary: "MySQL 连接使用率严重 ({{ $labels.instance }})"
```

```bash
# 写入并通知 Prometheus 重载（命令由运维执行；本技能记录原文件用于回滚）
cp /etc/prometheus/rules/mysql_alert.yml /etc/prometheus/rules/mysql_alert.yml.bak
# 写入新规则后：
curl -X POST http://<prometheus>:9090/-/reload  # （须人工授权后执行）
```
**回滚**: `cp /etc/prometheus/rules/mysql_alert.yml.bak /etc/prometheus/rules/mysql_alert.yml; curl -X POST http://<prometheus>:9090/-/reload`（须人工授权后执行）

## 静默配置（参考）
```
# 维护窗口静默（Alertmanager silences API 或 Web）
POST /api/v2/silences  { matchers:[{name:instance,value:<host>}], endsAt:<time> }
```

## 变更后验证
- Prometheus → Alerts 页面确认规则已加载（STATE 正常）。
- 临时构造越阈值验证告警触发（或在非生产验证）；确认通知渠道收到。

## 异常处理
- 规则语法错误时拒绝写入并提示；重载失败回退到备份文件。
- 不暴露原始报错栈，返回结构化错误提示。
