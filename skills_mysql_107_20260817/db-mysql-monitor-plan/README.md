# MySQL 监控平台搭建方案

## 能力简介
本技能根据场景生成 MySQL 监控平台搭建方案：Prometheus+Grafana 或 PMM 部署架构、mysqld_exporter 部署与采集配置、仪表盘（QPS/连接/Buffer Pool/复制延迟/慢查询）、数据源与告警接入。本技能为只读方案（query 级），不直接部署。自包含、单一职责。

## 适用场景
- 新建/补齐 MySQL 监控体系
- PMM 快速接入
- 自建 Prometheus 监控规划

## 触发话术
- "帮我规划一套 MySQL 的 Prometheus 监控"
- "怎么用 PMM 接入这台实例"
- "给 MySQL 监控配一套仪表盘和告警"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| scenario_desc | string | 是 | | 监控场景描述（如：自建Prometheus监控3台主从 / PMM快速接入 / 仅Grafana仪表盘） |

## 输出示例
```
场景: 自建Prometheus监控3台主从
━━━━━━━━━━━━━━━
架构: mysqld_exporter(每台) → Prometheus → Grafana
采集: QPS/连接/Buffer Pool/复制延迟/慢查询
部署命令(输出):
  mysqld_exporter --web.listen-address=:9104
  prometheus.yml 抓取配置片段
  grafana 导入 Percona MySQL Dashboard
监控账号: CREATE USER 'mysqld_exporter'@'...' ...
告警接入: 见 alert-rule 技能
注意: 仅输出方案，不直接部署
```

## 安全边界
- 本技能安全等级为 query（tags: db-ops），仅输出架构与命令步骤。
- 不直接部署监控组件、不修改被监控实例配置。

## 禁用场景
- 不直接部署监控组件（docker/prometheus/mysqld_exporter）
- 不修改被监控实例配置

## 版本记录
- v1.0.0（2026-07-24）：新建。按出厂标准化落地，单一职责「监控平台搭建方案」（query/db-ops），覆盖 Prometheus+Grafana/PMM、mysqld_exporter、仪表盘与数据源，不直接部署。
