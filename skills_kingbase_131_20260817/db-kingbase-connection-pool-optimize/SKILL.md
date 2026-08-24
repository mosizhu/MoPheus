---
name: "db-kingbase-connection-pool-optimize"
description: "Kingbase连接池优化建议技能。分析连接数使用、空闲连接、连接来源，给出连接池大小建议与保活策略。适用场景：连接数过高或频繁耗尽；空闲连接过多导致资源浪费；连接池大小规划。禁用场景：不修改连接参数；不执行KILL连接操作；仅分析与建议"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "数据库名称（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 连接池优化建议

## 核心能力

分析连接数使用率、空闲连接、连接来源IP分布、长事务会话，给出连接池大小建议、保活策略、超时配置优化方案。

## 适用场景

- 连接数过高或频繁耗尽
- 空闲连接过多导致资源浪费
- 连接池大小规划
- 应用连接超时排查

## 禁用场景

- 不修改连接参数
- 不执行KILL连接操作
- 仅分析与建议

## 分析查询参考

### 1. 连接数分析

```sql
-- 当前连接数与上限
SELECT count(*) as current_connections,
       (SELECT setting::int FROM sys_settings WHERE name = 'max_connections') as max_connections,
       round(count(*)::numeric / (SELECT setting::int FROM sys_settings WHERE name = 'max_connections') * 100, 2) as usage_pct
FROM sys_stat_activity;

-- 按状态分布
SELECT state, count(*) as cnt
FROM sys_stat_activity
GROUP BY state
ORDER BY cnt DESC;

-- 按数据库分布
SELECT datname, count(*) as cnt
FROM sys_stat_activity
WHERE datname IS NOT NULL
GROUP BY datname
ORDER BY cnt DESC;
```

### 2. 空闲连接分析

```sql
-- 空闲连接列表
SELECT pid, usename, datname, client_addr,
       now() - state_change as idle_duration,
       application_name
FROM sys_stat_activity
WHERE state = 'idle'
ORDER BY state_change ASC;

-- 长时间空闲连接（>10分钟）
SELECT pid, usename, datname, client_addr,
       now() - state_change as idle_duration
FROM sys_stat_activity
WHERE state = 'idle'
  AND now() - state_change > interval '10 minutes'
ORDER BY idle_duration DESC;
```

### 3. 连接来源分析

```sql
-- 按来源IP统计
SELECT client_addr, count(*) as conn_count
FROM sys_stat_activity
WHERE client_addr IS NOT NULL
GROUP BY client_addr
ORDER BY conn_count DESC;

-- 按应用名统计
SELECT application_name, count(*) as conn_count
FROM sys_stat_activity
WHERE application_name IS NOT NULL AND application_name != ''
GROUP BY application_name
ORDER BY conn_count DESC;
```

### 4. 长事务会话

```sql
-- 长事务检测
SELECT pid, usename, datname, state,
       now() - xact_start as xact_duration,
       now() - query_start as query_duration,
       query
FROM sys_stat_activity
WHERE xact_start IS NOT NULL
  AND now() - xact_start > interval '5 minutes'
ORDER BY xact_duration DESC;
```

## 连接池优化建议

### 连接池大小计算

```
最优连接数 = (核心数 * 2) + 有效磁盘数

示例: 8核CPU + 1块SSD
最优连接数 = (8 * 2) + 1 = 17

应用层连接池建议 = 最优连接数 * (1 + 空闲率20%) ≈ 20
```

### 超时参数建议

| 参数 | 建议值 | 说明 |
|------|--------|------|
| idle_timeout | 300s (5min) | 空闲连接超时回收 |
| tcp_keepalive_idle | 60s | TCP保活探测间隔 |
| tcp_keepalive_interval | 10s | 保活探测重试间隔 |
| tcp_keepalive_count | 3 | 保活探测失败次数 |
| statement_timeout | 300000ms (5min) | 语句超时 |
| idle_in_transaction_session_timeout | 60000ms (1min) | 空闲事务超时 |

### PgBouncer配置建议

```ini
[databases]
mydb = host=127.0.0.1 port=54321 dbname=mydb

[pgbouncer]
listen_addr = 0.0.0.0
listen_port = 6432
pool_mode = transaction
max_client_conn = 200
default_pool_size = 20
reserve_pool_size = 5
server_idle_timeout = 300
server_lifetime = 3600
query_wait_timeout = 30
```
