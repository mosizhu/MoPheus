---
name: "db-kingbase-alert-rule"
description: "Kingbase告警规则配置技能。核心能力：针对数据库指标生成告警规则（指标/阈值/分级/通知/静默）并轻量应用——输出Prometheus告警规则YAML、写入规则文件并重载，或登记到监控元数据表。适用场景：为连接使用率/复制延迟/缓存命中率/慢查询/磁盘空间等指标配置或调整告警。禁用场景：不修改被监控实例本身参数、不删除历史告警记录、不调整复制拓扑；变更前备份原规则文件，支持回滚。"
version: "v1.0.0"
tags:
  - "db-modify"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "alert_metric"
    type: "string"
    required: true
    default: ""
    desc: "告警指标名：connection_usage/replication_lag/cache_hit_ratio/disk_space/slow_query/long_txn/deadlock"
  - name: "alert_level"
    type: "string"
    required: false
    default: "warning"
    desc: "告警级别：warning/critical"
  - name: "threshold"
    type: "string"
    required: false
    default: ""
    desc: "告警阈值（如80表示80%）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 告警规则配置

> 针对Kingbase数据库核心指标生成告警规则并轻量应用，输出Prometheus告警规则YAML，支持写入规则文件并重载，或登记到监控元数据表。变更前备份原规则，支持回滚。

---

## 一、告警规则设计框架

```
需要配置告警
        |
    确定监控指标
    /           \
  连接类        性能类
  |             |
连接使用率    复制延迟
长事务        缓存命中率
死锁          慢查询
  |             |
设定阈值     设定阈值
  |             |
分级（warning/critical）
  |
输出YAML + 写入/重载
  |
记录回滚方案
```

### 1.1 告警指标与阈值矩阵

| 指标名 | 指标描述 | warning阈值 | critical阈值 | 采集来源 |
|--------|----------|-------------|-------------|----------|
| connection_usage | 连接使用率 | >80% | >90% | sys_settings + sys_stat_activity |
| replication_lag | 复制延迟 | >30s | >120s | sys_stat_replication |
| cache_hit_ratio | 缓存命中率 | <95% | <90% | sys_stat_database |
| disk_space | 磁盘使用率 | >80% | >90% | OS层df |
| slow_query | 慢查询数 | >10/min | >50/min | log_min_duration_statement |
| long_txn | 长事务 | >300s | >1800s | sys_stat_activity |
| deadlock | 死锁次数 | >0/min | >5/min | 日志 |

---

## 二、Prometheus告警规则YAML生成

### 2.1 连接使用率告警

```yaml
groups:
  - name: kingbase_connection
    rules:
      - alert: KingbaseConnectionUsageWarning
        expr: (kingbase_connections_active / kingbase_max_connections) * 100 > 80
        for: 5m
        labels:
          severity: warning
          database: kingbase
        annotations:
          summary: "Kingbase连接使用率超过80%"
          description: "实例 {{ $labels.instance }} 连接使用率为 {{ $value }}%"

      - alert: KingbaseConnectionUsageCritical
        expr: (kingbase_connections_active / kingbase_max_connections) * 100 > 90
        for: 2m
        labels:
          severity: critical
          database: kingbase
        annotations:
          summary: "Kingbase连接使用率超过90%（紧急）"
          description: "实例 {{ $labels.instance }} 连接使用率为 {{ $value }}%，可能即将耗尽"
```

### 2.2 复制延迟告警

```yaml
  - name: kingbase_replication
    rules:
      - alert: KingbaseReplicationLagWarning
        expr: kingbase_replication_lag_seconds > 30
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "Kingbase复制延迟超过30秒"
          description: "备库 {{ $labels.standby }} 延迟 {{ $value }}秒"

      - alert: KingbaseReplicationLagCritical
        expr: kingbase_replication_lag_seconds > 120
        for: 2m
        labels:
          severity: critical
        annotations:
          summary: "Kingbase复制延迟超过120秒（紧急）"
          description: "备库 {{ $labels.standby }} 延迟 {{ $value }}秒，数据不一致风险"
```

### 2.3 缓存命中率告警

```yaml
  - name: kingbase_cache
    rules:
      - alert: KingbaseCacheHitRatioWarning
        expr: kingbase_cache_hit_ratio < 95
        for: 10m
        labels:
          severity: warning
        annotations:
          summary: "Kingbase缓存命中率低于95%"
          description: "实例 {{ $labels.instance }} 命中率 {{ $value }}%，建议检查shared_buffers"
```

### 2.4 长事务告警

```yaml
  - name: kingbase_transaction
    rules:
      - alert: KingbaseLongTransactionWarning
        expr: kingbase_long_transaction_count{threshold="300s"} > 0
        for: 1m
        labels:
          severity: warning
        annotations:
          summary: "Kingbase存在长事务（>5分钟）"
          description: "实例 {{ $labels.instance }} 有 {{ $value }} 个长事务"

      - alert: KingbaseLongTransactionCritical
        expr: kingbase_long_transaction_count{threshold="1800s"} > 0
        for: 1m
        labels:
          severity: critical
        annotations:
          summary: "Kingbase存在超长事务（>30分钟）"
          description: "实例 {{ $labels.instance }} 有 {{ $value }} 个超长事务，可能阻塞VACUUM"
```

### 2.5 死锁告警

```yaml
  - name: kingbase_deadlock
    rules:
      - alert: KingbaseDeadlockDetected
        expr: increase(kingbase_deadlocks_total[1m]) > 0
        for: 0m
        labels:
          severity: critical
        annotations:
          summary: "Kingbase检测到死锁"
          description: "实例 {{ $labels.instance }} 在1分钟内发生 {{ $value }} 次死锁"
```

---

## 三、指标采集SQL（供exporter参考）

```sql
-- 连接使用率
SELECT
    count(*) AS active_connections,
    (SELECT setting::int FROM sys_settings WHERE name='max_connections') AS max_connections,
    round(count(*)::numeric / (SELECT setting::int FROM sys_settings WHERE name='max_connections') * 100, 2) AS usage_pct
FROM sys_stat_activity
WHERE state <> 'idle';

-- 复制延迟
SELECT
    application_name,
    client_addr,
    state,
    sync_state,
    sent_lsn, write_lsn, flush_lsn, replay_lsn,
    sent_lsn - replay_lsn AS lag_bytes
FROM sys_stat_replication;

-- 缓存命中率
SELECT
    datname,
    blks_hit,
    blks_read,
    round(blks_hit::numeric / nullif(blks_hit + blks_read, 0) * 100, 2) AS hit_ratio_pct
FROM sys_stat_database
WHERE datname NOT IN ('template0','template1','postgres');

-- 长事务
SELECT
    count(*) AS long_txn_count
FROM sys_stat_activity
WHERE state <> 'idle'
  AND xact_start < now() - interval '5 minutes';
```

---

## 四、变更流程与回滚

### 4.1 变更步骤

1. 备份当前规则文件：`cp rules.yml rules.yml.bak.$(date +%Y%m%d%H%M%S)`
2. 追加或修改规则YAML
3. 重载Prometheus：`curl -X POST http://prometheus:9090/-/reload`
4. 验证规则加载：`curl http://prometheus:9090/api/v1/rules`

### 4.2 回滚方案

```bash
# 回滚规则文件
cp rules.yml.bak.$(date +%Y%m%d%H%M%S) rules.yml
curl -X POST http://prometheus:9090/-/reload
```

---

## 五、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-alert-rule:
- "告警" / "告警规则" / "阈值配置" / "alert"
- "连接告警" / "复制延迟告警" / "缓存告警"
- "磁盘告警" / "慢查询告警" / "死锁告警"
- "Prometheus规则" / "告警分级" / "通知配置"
```
