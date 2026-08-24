---


name: "db-dm-alert-rule"
description: "达梦告警规则配置技能（可控轻量变更）。核心能力：针对数据库指标生成告警规则（指标/阈值/分级/通知/静默）并轻量应用——输出Prometheus告警规则YAML、写入规则文件并重载，或登记到监控元数据表。适用场景：为连接使用率/内存使用率/数据守护延迟/表空间使用率/慢查询/归档空间等指标配置或调整告警。禁用场景：不修改被监控实例本身参数、不删除历史告警记录、不调整复制拓扑；变更前备份原规则文件，支持回滚。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
  - name: "metric"
    type: "string"
    required: true
    default: ""
    desc: "告警指标：connection_usage/memory_usage/dg_delay/tablespace_usage/slow_queries/archive_space"
  - name: "threshold"
    type: "string"
    required: true
    default: ""
    desc: "告警阈值（如：连接使用率80 / 守护延迟10 / 表空间使用率85）"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 告警规则配置

> 针对达梦数据库指标生成告警规则（指标/阈值/分级/通知/静默）并轻量应用：输出 Prometheus 告警规则 YAML、写入规则文件并重载。内置回滚。自包含。

## 核心能力
- 单一职责：告警规则配置生成与轻量应用（可控轻量变更）。

## 适用场景
- 为连接使用率 / 内存使用率 / 数据守护延迟 / 表空间使用率 / 慢查询 / 归档空间等指标配置或调整告警。

## 禁用场景
- 不修改被监控实例本身参数、不删除历史告警记录、不调整数据守护拓扑。
- 变更前备份原规则文件，支持回滚；仅按需手动触发。

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 规则目录 | `ls /etc/prometheus/rules/` | 目录存在可写 |
| 原规则备份 | `cp dm_alert.yml dm_alert.yml.bak` | 备份成功 |
| 阈值合理性 | 与基线核对 | 不高于严重基线 |

## 指标 → 采集查询/分级/通知映射

| metric | 达梦采集查询 | 警告 | 严重 | 通知 |
|--------|-------------|------|------|------|
| connection_usage | `SELECT COUNT(*) FROM V$SESSIONS WHERE STATE='ACTIVE';` 对比 MAX_SESSIONS | 70% | 85% | 值班 |
| memory_usage | `SELECT * FROM V$BUFFERPOOL;` 计算命中率和使用率 | 80% | 90% | DBA |
| dg_delay | `SELECT * FROM V$DMWATCHER;` 检查MAL延迟 | 5s | 30s | 值班+DBA |
| tablespace_usage | `SELECT * FROM DBA_TABLESPACE_USAGE_METRICS;` | 80% | 90% | 值班 |
| slow_queries | 慢查询日志统计（MONITOR_SQL_TIME阈值） | 10/分 | 50/分 | 值班 |
| archive_space | `SELECT * FROM V$ARCHIVE_DEST;` 归档空间使用率 | 75% | 85% | 值班+DBA |

## 轻量应用：生成并写入告警规则

```yaml
# /etc/prometheus/rules/dm_alert.yml（示例：连接使用率）
groups:
  - name: dm_alerts
    rules:
      - alert: DMConnectionUsageWarning
        expr: dm_sessions_active / dm_max_sessions * 100 > 70
        for: 2m
        labels: { severity: warning }
        annotations:
          summary: "达梦连接使用率警告 ({{ $labels.instance }})"
      - alert: DMConnectionUsageCritical
        expr: dm_sessions_active / dm_max_sessions * 100 > 85
        for: 1m
        labels: { severity: critical }
        annotations:
          summary: "达梦连接使用率严重 ({{ $labels.instance }})"
      - alert: DMDGDelayCritical
        expr: dm_dg_delay_seconds > 30
        for: 1m
        labels: { severity: critical }
        annotations:
          summary: "达梦数据守护延迟严重 ({{ $labels.instance }})"
      - alert: DMTablespaceUsageCritical
        expr: dm_tablespace_used_percent > 90
        for: 5m
        labels: { severity: critical }
        annotations:
          summary: "达梦表空间使用率严重 ({{ $labels.instance }})"
      - alert: DMArchiveSpaceCritical
        expr: dm_archive_space_used_percent > 85
        for: 5m
        labels: { severity: critical }
        annotations:
          summary: "达梦归档空间使用率严重 ({{ $labels.instance }})"
```

```bash
# 写入并通知 Prometheus 重载（命令由运维执行；本技能记录原文件用于回滚）
cp /etc/prometheus/rules/dm_alert.yml /etc/prometheus/rules/dm_alert.yml.bak
# 写入新规则后：
curl -X POST http://<prometheus>:9090/-/reload  # （须人工授权后执行）
```
**回滚**: `cp /etc/prometheus/rules/dm_alert.yml.bak /etc/prometheus/rules/dm_alert.yml; curl -X POST http://<prometheus>:9090/-/reload`（须人工授权后执行）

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
