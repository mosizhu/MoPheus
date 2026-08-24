---
name: "db-kingbase-monitor-plan"
description: "Kingbase监控平台搭建方案技能。根据场景生成监控平台搭建方案——Prometheus+Grafana部署架构、kingbase_exporter配置、仪表盘（QPS/连接/缓存命中/复制延迟/慢查询/WAL）、数据源与告警规则接入。注意Kingbase使用sys_前缀系统视图。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
version: "v1.0.0"
tags:
  - "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标Kingbase实例地址"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---

# Kingbase 监控平台搭建方案

## 一、监控架构选型

| 方案 | 组件 | 适用场景 | 优点 | 缺点 |
|------|------|---------|------|------|
| Prometheus+Grafana | kingbase_exporter+Grafana | 通用/云原生 | 开源免费、生态好 | 需自行维护 |
| Zabbix | Zabbix Agent+模板 | 企业级传统运维 | 功能全面 | 配置复杂 |
| Kingbase自带工具 | sys_monitor/日志分析 | 轻量监控 | 无需额外部署 | 功能有限 |
| 商业APM | 厂商提供 | 全链路监控 | 深度集成 | 成本高 |

## 二、Prometheus + Grafana 部署架构

```
[Kingbase] <--(SQL/DMV)--> [kingbase_exporter] <--(scrape)--> [Prometheus] --> [Grafana]
                                        |
                                        +--> [Alertmanager] --> [通知渠道]
```

### 2.1 部署配置

```yaml
# docker-compose.yml
version: '3.8'
services:
  prometheus:
    image: prom/prometheus:latest
    container_name: prometheus
    ports: ["9090:9090"]
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml
      - ./alerts.yml:/etc/prometheus/alerts.yml
      - prometheus_data:/prometheus

  grafana:
    image: grafana/grafana:latest
    container_name: grafana
    ports: ["3000:3000"]
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=YourPassword
    volumes:
      - grafana_data:/var/lib/grafana

  kingbase_exporter:
    image: kingbase/kingbase-exporter:latest
    container_name: kingbase_exporter
    ports: ["9187:9187"]
    environment:
      - DATA_SOURCE_NAME=kingbase://monitor_user:MonitorPassw0rd@10.0.0.10:54321/prod?sslmode=disable
    depends_on: [prometheus]

  alertmanager:
    image: prom/alertmanager:latest
    container_name: alertmanager
    ports: ["9093:9093"]
    volumes:
      - ./alertmanager.yml:/etc/alertmanager/alertmanager.yml

volumes:
  prometheus_data:
  grafana_data:
```

### 2.2 Prometheus 抓取配置

```yaml
# prometheus.yml
global:
  scrape_interval: 15s
  evaluation_interval: 15s

rule_files:
  - "alerts.yml"

alerting:
  alertmanagers:
    - static_configs:
        - targets: ['alertmanager:9093']

scrape_configs:
  - job_name: 'kingbase'
    static_configs:
      - targets: ['kingbase_exporter:9187']
        labels:
          instance: 'kingbase-prod-01'
          env: 'production'
```

## 三、监控仪表盘指标体系

### 3.1 核心指标清单

| 指标分类 | 关键指标 | 告警阈值 | 说明 |
|---------|---------|---------|------|
| 连接 | active_connections | >max_connections×80% | 连接数过高 |
| 连接 | idle_in_transaction | >0持续5min | 长事务 |
| 缓存 | cache_hit_ratio | <95% Warning, <90% Critical | 命中率 |
| 事务 | transactions_per_sec | 突增/突降 | TPS异常 |
| WAL | wal_lag_bytes | >1GB | WAL积压 |
| WAL | wal_files_count | >100 | WAL文件过多 |
| 复制 | replication_lag_seconds | >30s Warning, >120s Critical | 复制延迟 |
| 复制 | replication_slot_lag | >500MB | 复制槽积压 |
| 锁 | lock_waits_count | 持续>0 | 锁等待 |
| 锁 | deadlock_count | >0 | 死锁 |
| 空间 | database_size_growth | 日增长异常 | 空间增长 |
| 慢查询 | slow_query_count | 持续增加 | 慢查询 |
| 检查点 | checkpoint_frequency | 频率异常 | 检查点压力 |

### 3.2 自定义采集SQL

```sql
-- 连接数监控（使用sys_前缀视图）
SELECT count(*) AS total_connections,
       count(*) FILTER (WHERE state = 'active') AS active,
       count(*) FILTER (WHERE state = 'idle') AS idle,
       count(*) FILTER (WHERE state = 'idle in transaction') AS idle_in_txn,
       count(*) FILTER (WHERE wait_event IS NOT NULL) AS waiting
FROM sys_stat_activity
WHERE backend_type = 'client backend';

-- 缓存命中率（使用sys_stat_database）
SELECT datname,
       blks_read,
       blks_hit,
       CASE WHEN blks_read + blks_hit > 0
            THEN round(blks_hit::numeric / (blks_read + blks_hit) * 100, 2)
            ELSE 100 END AS hit_ratio_pct
FROM sys_stat_database
WHERE datname IS NOT NULL;

-- 复制延迟监控（主库执行）
SELECT application_name,
       client_addr,
       state,
       sync_state,
       sys_wal_lsn_diff(sys_current_wal_lsn(), replay_lsn) AS lag_bytes,
       replay_lag,
       write_lag,
       flush_lag
FROM sys_stat_replication;

-- 复制槽积压
SELECT slot_name,
       active,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS retained_bytes
FROM sys_replication_slots;

-- 锁等待监控（使用sys_前缀视图）
SELECT l.locktype,
       l.relation::regclass AS table_name,
       l.mode,
       l.granted,
       a.usename,
       a.query,
       a.state,
       now() - a.query_start AS wait_duration
FROM sys_locks l
JOIN sys_stat_activity a ON l.pid = a.pid
WHERE NOT l.granted
ORDER BY wait_duration DESC;

-- WAL生成速率
SELECT wal_records,
       wal_fpi,
       wal_bytes,
       wal_buffers_full,
       wal_write,
       wal_sync,
       stats_reset
FROM sys_stat_wal;

-- 表膨胀检测
SELECT schemaname,
       relname,
       n_live_tup,
       n_dead_tup,
       CASE WHEN n_live_tup > 0
            THEN round(n_dead_tup::numeric / n_live_tup * 100, 2)
            ELSE 0 END AS dead_pct,
       last_autovacuum,
       last_autoanalyze
FROM sys_stat_user_tables
WHERE n_dead_tup > 1000
ORDER BY n_dead_tup DESC
LIMIT 20;
```

## 四、告警规则配置

```yaml
# alerts.yml
groups:
  - name: kingbase_alerts
    rules:
      # 连接数过高
      - alert: KingbaseHighConnections
        expr: kingbase_active_connections / kingbase_max_connections > 0.8
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "Kingbase连接数过高 ({{ $value | humanizePercentage }})"
          description: "实例 {{ $labels.instance }} 连接使用率超过80%"

      # 缓存命中率低
      - alert: KingbaseLowCacheHitRatio
        expr: kingbase_cache_hit_ratio < 90
        for: 10m
        labels:
          severity: critical
        annotations:
          summary: "Kingbase缓存命中率低 ({{ $value }}%)"

      # 复制延迟
      - alert: KingbaseReplicationLag
        expr: kingbase_replication_lag_seconds > 120
        for: 5m
        labels:
          severity: critical
        annotations:
          summary: "Kingbase复制延迟超过120秒"

      # 复制槽积压
      - alert: KingbaseReplicationSlotLag
        expr: kingbase_replication_slot_lag_bytes > 536870912
        for: 10m
        labels:
          severity: warning
        annotations:
          summary: "复制槽积压超过512MB"

      # 死锁
      - alert: KingbaseDeadlock
        expr: increase(kingbase_deadlocks_total[5m]) > 0
        labels:
          severity: critical
        annotations:
          summary: "检测到死锁"

      # WAL积压
      - alert: KingbaseWALAccumulation
        expr: kingbase_wal_files > 100
        for: 10m
        labels:
          severity: warning
        annotations:
          summary: "WAL文件数量超过100"

      # 数据库空间增长
      - alert: KingbaseDiskSpaceLow
        expr: kingbase_database_size_bytes / kingbase_database_max_size_bytes > 0.85
        for: 30m
        labels:
          severity: warning
        annotations:
          summary: "数据库空间使用率超过85%"
```

## 五、监控账号创建

```sql
-- 创建监控账号（只读）
CREATE USER monitor_user WITH PASSWORD 'MonitorPassw0rd' CONNECTION LIMIT 10;

-- 授予监控权限
GRANT CONNECT ON DATABASE prod TO monitor_user;
GRANT USAGE ON SCHEMA public TO monitor_user;

-- 授予系统视图查询权限
GRANT SELECT ON sys_stat_activity TO monitor_user;
GRANT SELECT ON sys_stat_database TO monitor_user;
GRANT SELECT ON sys_stat_replication TO monitor_user;
GRANT SELECT ON sys_replication_slots TO monitor_user;
GRANT SELECT ON sys_locks TO monitor_user;
GRANT SELECT ON sys_stat_wal TO monitor_user;
GRANT SELECT ON sys_stat_user_tables TO monitor_user;

-- 配置sys_hba.conf允许监控连接
-- host prod monitor_user 10.0.0.0/24 scram-sha-256
```
