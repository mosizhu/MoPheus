---
name: "db-mysql-monitor-plan"
description: "MySQL监控平台搭建方案技能（只读方案）。核心能力：根据场景生成监控平台搭建方案——Prometheus+Grafana 或 PMM 部署架构、mysqld_exporter 部署与采集配置、仪表盘（QPS/连接/Buffer Pool/复制延迟/慢查询）、数据源与告警接入。适用场景：新建/补齐MySQL监控体系、PMM快速接入、自建Prometheus监控规划。禁用场景：不直接部署监控组件（不运行docker/prometheus/mysqld_exporter）、不修改被监控实例配置；仅输出架构与命令步骤，由运维部署。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "scenario_desc"
    type: "string"
    required: true
    default: ""
    desc: "监控场景描述（如：自建Prometheus监控3台主从 / PMM快速接入 / 仅Grafana仪表盘）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 监控平台搭建方案

> 根据场景生成监控平台搭建方案：Prometheus+Grafana 或 PMM 部署架构、mysqld_exporter 部署与采集配置、仪表盘、数据源与告警接入。本技能为 query 级方案，不直接部署。自包含。

## 核心能力
- 单一职责：监控平台搭建方案生成（架构 + 采集 + 仪表盘 + 数据源）。

## 适用场景
- 新建/补齐 MySQL 监控体系、PMM 快速接入、自建 Prometheus 监控规划。

## 禁用场景 / 安全边界
- 不直接部署监控组件（不运行 docker/prometheus/mysqld_exporter）、不修改被监控实例配置。
- 仅输出架构与命令步骤，由运维部署；单次生成耗时 ≤3s。

## 监控指标体系

| 维度 | 关键指标 | 数据源 |
|------|---------|--------|
| 吞吐 | QPS/TPS、Com_* | mysqld_exporter |
| 连接 | Threads_connected/running、使用率 | mysqld_exporter |
| 缓存 | Buffer Pool 命中率 | mysqld_exporter |
| 复制 | Seconds_Behind_Source、IO/SQL线程 | mysqld_exporter |
| 查询 | Slow_queries、活跃长事务 | mysqld_exporter |
| 资源 | CPU/IO/内存（节点 exporter） | node_exporter |

## 方案A：自建 Prometheus + Grafana

```bash
# mysqld_exporter（命令仅输出，不执行）
mysqld_exporter \
  --config.my-cnf=/etc/mysqld_exporter.cnf \
  --web.listen-address=:9104

# prometheus.yml 抓取配置（片段）
# scrape_configs:
#   - job_name: mysql
#     static_configs:
#       - targets: ['mysql-host:9104']

# grafana 数据源: 添加 Prometheus URL
# 仪表盘: 导入 Percona 提供的 MySQL Dashboard（ID 7362 等）
```

## 方案B：PMM（Percona Monitoring & Management）

```bash
# PMM Server（命令仅输出，不执行）
docker run -d -p 80:80 -p 443:443 --name pmm-server percona/pmm-server:latest

# 被监控端注册
pmm-admin config --server-insecure-tls --server-url=https://<admin>:<pwd>@<pmm-server>:443
pmm-admin add mysql --query-source=perfschema --username=<mon_user> --password=<pwd> <instance_alias> <host>:3306
```

## 监控账号建议（在被监控实例上由运维创建）
```sql
CREATE USER 'mysqld_exporter'@'monitor-host' IDENTIFIED BY '<pwd>' WITH MAX_USER_CONNECTIONS 10;
GRANT PROCESS, REPLICATION CLIENT, SELECT ON *.* TO 'mysqld_exporter'@'monitor-host';
```

## 仪表盘与告警接入
- 仪表盘覆盖：QPS/连接/Buffer Pool/复制延迟/慢查询 TOP。
- 告警接入：Prometheus Alertmanager 或 PMM Integrated Alerting，指标/阈值/分级/通知见 alert-rule 技能。

## 异常处理
- 本技能仅生成方案，不直接部署、不暴露原始报错栈。
