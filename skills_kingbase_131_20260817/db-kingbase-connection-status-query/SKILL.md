---
name: "db-kingbase-connection-status-query"
description: "Kingbase连接与会话状态查询技能。核心能力：查询连接数使用率、会话状态分布、空闲连接列表、长事务会话、连接来源统计、等待事件分析。适用场景：连接数监控、会话状态分析、连接来源排查、等待事件定位。禁用场景：不修改连接参数。"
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
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# db-kingbase-connection-status-query

## 一、推理框架

```text
[用户请求]
    |
    +-- 查询连接数使用情况? --> 执行 sys_stat_activity / sys_stat_database 连接统计
    +-- 查询会话状态分布? --> 执行 sys_stat_activity 分组统计
    +-- 查询空闲/长事务连接? --> 执行 sys_stat_activity WHERE state='idle in transaction'
    +-- 查询连接来源IP? --> 执行 sys_stat_activity 按client_addr分组
    +-- 等待事件分析? --> 执行 sys_stat_activity WHERE wait_event_type IS NOT NULL
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- 连接类请求按维度（总数/状态/来源/等待事件）路由到只读查询
- 长事务定义为：xact_start距当前超过10分钟且state非idle
- 本技能为纯诊断，不执行任何连接参数调整或连接终止操作；变更类请求（max_connections、idle超时、清理连接等）交由 DBA 按变更流程处理

## 二、查询/操作SQL章节

### 2.1 连接数使用率查询

```sql
-- 查询总体连接数与max_connections使用率
SELECT count(*) as current_connections,
       (SELECT setting::int FROM sys_settings WHERE name='max_connections') as max_connections,
       round(count(*)::numeric / (SELECT setting::int FROM sys_settings WHERE name='max_connections') * 100, 2) as usage_pct
FROM sys_stat_activity;

-- 按数据库统计连接数
SELECT datname, count(*) as connections
FROM sys_stat_activity
WHERE datname IS NOT NULL
GROUP BY datname
ORDER BY connections DESC;

-- 按用户统计连接数
SELECT usename, count(*) as connections
FROM sys_stat_activity
GROUP BY usename
ORDER BY connections DESC;
```

### 2.2 会话状态分布查询

```sql
-- 会话状态总体分布
SELECT state, count(*) as session_count
FROM sys_stat_activity
GROUP BY state
ORDER BY session_count DESC;

-- 活跃会话详情（排除系统进程）
SELECT pid, usename, datname, application_name, client_addr,
       state, wait_event_type, wait_event,
       query_start, state_change,
       left(query, 100) as query_preview
FROM sys_stat_activity
WHERE state = 'active'
  AND query NOT LIKE '%sys_stat_activity%'
ORDER BY query_start;

-- 空闲会话详情
SELECT pid, usename, datname, application_name, client_addr,
       state, current_timestamp - state_change as idle_duration,
       left(query, 100) as last_query_preview
FROM sys_stat_activity
WHERE state = 'idle'
ORDER BY state_change;
```

### 2.3 长事务与空闲事务查询

```sql
-- 查询长事务（运行超过10分钟）
SELECT pid, usename, datname, state,
       current_timestamp - xact_start as xact_duration,
       current_timestamp - query_start as query_duration,
       left(query, 150) as query_preview
FROM sys_stat_activity
WHERE xact_start IS NOT NULL
  AND current_timestamp - xact_start > interval '10 minutes'
ORDER BY xact_start;

-- 查询空闲事务（idle in transaction）
SELECT pid, usename, datname, state,
       current_timestamp - xact_start as xact_duration,
       current_timestamp - state_change as idle_duration,
       left(query, 150) as query_preview
FROM sys_stat_activity
WHERE state = 'idle in transaction'
ORDER BY state_change;

-- 查询长时间空闲事务（超过5分钟）
SELECT pid, usename, datname, state,
       current_timestamp - xact_start as xact_duration,
       current_timestamp - state_change as idle_duration
FROM sys_stat_activity
WHERE state = 'idle in transaction'
  AND current_timestamp - state_change > interval '5 minutes'
ORDER BY state_change;
```

### 2.4 连接来源统计

```sql
-- 按客户端IP统计连接数
SELECT client_addr, count(*) as connections,
       count(*) FILTER (WHERE state = 'active') as active_count,
       count(*) FILTER (WHERE state = 'idle') as idle_count
FROM sys_stat_activity
WHERE client_addr IS NOT NULL
GROUP BY client_addr
ORDER BY connections DESC;

-- 按应用名统计连接数
SELECT application_name, count(*) as connections,
       count(*) FILTER (WHERE state = 'active') as active_count
FROM sys_stat_activity
GROUP BY application_name
ORDER BY connections DESC;

-- 按后端类型统计
SELECT backend_type, count(*) as connections
FROM sys_stat_activity
GROUP BY backend_type
ORDER BY connections DESC;
```

### 2.5 等待事件分析

```sql
-- 等待事件总体分布
SELECT wait_event_type, wait_event, count(*) as waiting_count
FROM sys_stat_activity
WHERE wait_event_type IS NOT NULL
GROUP BY wait_event_type, wait_event
ORDER BY waiting_count DESC;

-- 按等待事件类型汇总
SELECT wait_event_type, count(*) as waiting_count
FROM sys_stat_activity
WHERE wait_event_type IS NOT NULL
GROUP BY wait_event_type
ORDER BY waiting_count DESC;

-- 当前正在等待的会话详情
SELECT pid, usename, datname, state, wait_event_type, wait_event,
       current_timestamp - query_start as waiting_duration,
       left(query, 150) as query_preview
FROM sys_stat_activity
WHERE wait_event_type IS NOT NULL
ORDER BY query_start;
```

### 2.6 连接历史统计（sys_stat_database）

```sql
-- 各数据库累计连接与活跃度统计
SELECT datname, numbackends as current_backends,
       xact_commit as total_commits,
       xact_rollback as total_rollbacks,
       round(xact_rollback::numeric / nullif(xact_commit + xact_rollback, 0) * 100, 4) as rollback_ratio,
       blks_read, blks_hit,
       round(blks_hit::numeric / nullif(blks_read + blks_hit, 0) * 100, 2) as cache_hit_pct
FROM sys_stat_database
WHERE datname IS NOT NULL
ORDER BY numbackends DESC;
```

## 三、能力边界与关联技能定位

### 本技能定位
连接与会话状态专项查询技能。负责深度会话分析、连接来源统计、等待事件分析、长事务/空闲事务排查。连接数限制调整（max_connections、空闲超时等）超出本技能范围，交由 DBA 通过变更流程执行，本技能仅提供连接与会话诊断信息。

### 与关联技能的边界划分

#### 与 basic-check 的边界

| 维度 | 本技能（connection-status-query） | basic-check |
|------|----------------------------------|-------------|
| 连接数概览 | 深度分析 | 概览级（使用率阈值评估） |
| 会话状态分布 | 核心能力（多维度细分） | 不涉及 |
| 空闲连接 / 长事务 | 核心能力（详情与诊断） | 仅统计数量 |
| 连接来源IP / 应用 | 核心能力（分组统计） | 不涉及 |
| 等待事件分析 | 核心能力 | 不涉及 |
| 连接参数调整 | 超出范围（纯诊断） | 仅输出建议 |

### 异常/深度分析引导路径
- 当 basic-check 巡检发现连接数异常时，引导调用本技能做深度会话分析
- 当发现锁等待/死锁问题时，建议调用【db-kingbase-lock-status-query】
- 当需要密码策略与账号安全检查时，建议调用【db-kingbase-password-check】

---

## 四、推理总结

本技能聚焦Kingbase连接与会话状态查询。核心覆盖维度：
- 连接数使用率：当前连接数 / max_connections
- 会话状态分布：active / idle / idle in transaction 等
- 长事务/空闲事务：识别潜在阻塞源
- 连接来源：client_addr / application_name 维度的连接分布
- 等待事件：wait_event_type / wait_event 分析

本技能为纯诊断技能，仅读取 sys_stat_activity / sys_stat_database 等系统视图呈现连接与会话状态，不执行任何连接参数调整、连接终止或内核级参数修改操作。
