---
name: "db-mysql-connection-status-query"
description: "MySQL连接与会话状态查询技能（只读）。核心能力：查询连接数使用率、会话状态分布、空闲连接列表、长事务会话、连接来源统计。适用场景：连接数监控、会话状态分析、连接来源排查、空闲事务检测。禁用场景：不执行KILL连接操作、不修改连接参数（wait_timeout/max_connections等）、不执行连接池配置变更、自包含、单一职责。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 连接与会话状态查询

> 只读查询 MySQL 实例的连接数与会话状态，提供连接问题推理链与排查建议。本技能不发起任何写操作，自包含。

## 核心能力
- 单一职责：连接与会话状态查询。

## 适用场景
- 连接数监控、会话状态分析、连接来源排查、空闲事务检测。

## 禁用场景 / 安全边界
- 不执行 KILL 连接操作、不修改连接参数（wait_timeout / max_connections 等）、不执行连接池配置变更。
- 仅按需手动触发，单次执行耗时 ≤3s，无第三方依赖、无外部资源引用。

## 推理框架：连接问题诊断链

```
用户报告连接失败/连接慢/连接数满
    |
    v
[步骤1] 检查当前连接数 vs max_connections
    | 已达上限 → 步骤2（连接风暴排查）
    | 未达上限 → 步骤3（连接来源与状态分布）
    v
[步骤2] 连接风暴排查
    | 大量idle → 连接池未关闭/空闲事务
    | 大量活跃 → 慢查询堆积/锁等待
    | 特定IP突增 → 攻击或应用bug
    v
[步骤3] 检查连接来源与状态分布
    | 大量idle in transaction → 未提交事务
    | 特定用户连接多 → 应用连接池配置
    v
[步骤4] 检查网络与认证（认证失败/网络超时）
    v
[步骤5] 生成诊断报告与建议（仅建议，不执行变更）
```

## 连接数监控

```sql
-- 当前连接概览
SHOW STATUS LIKE 'Threads_connected';
SHOW STATUS LIKE 'Threads_running';
SHOW STATUS LIKE 'Max_used_connections';

-- 连接使用率
SELECT VARIABLE_VALUE AS threads_connected,
       @@max_connections AS max_connections,
       ROUND(VARIABLE_VALUE / @@max_connections * 100, 2) AS connection_usage_pct
FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Threads_connected';
```

## 连接状态分布

```sql
-- 连接状态明细
SELECT id, user, host, db, command, time, state, LEFT(info, 100) AS query_preview
FROM information_schema.processlist ORDER BY time DESC;
```

## 连接来源分析

```sql
-- 按用户统计
SELECT user, COUNT(*) AS connection_count, GROUP_CONCAT(DISTINCT host) AS hosts
FROM information_schema.processlist WHERE id != CONNECTION_ID()
GROUP BY user ORDER BY connection_count DESC;

-- 按来源IP统计
SELECT SUBSTRING_INDEX(host, ':', 1) AS client_ip, COUNT(*) AS connection_count
FROM information_schema.processlist WHERE host != 'localhost'
GROUP BY client_ip ORDER BY connection_count DESC;
```

## 长时间运行查询与空闲事务

```sql
-- 运行时间超过60秒的查询
SELECT id, user, host, db, command, time, state, info
FROM information_schema.processlist
WHERE command != 'Sleep' AND time > 60 ORDER BY time DESC;

-- 处于 Sleep 但持有锁的连接（潜在问题）
SELECT p.id, p.user, p.host, p.db, p.time AS sleep_seconds,
       t.trx_id, t.trx_state, t.trx_started
FROM information_schema.processlist p
JOIN information_schema.innodb_trx t ON p.id = t.trx_mysql_thread_id
WHERE p.command = 'Sleep' ORDER BY p.time DESC;
```

## 连接风暴推理

| 症状 | 可能根因 | 验证命令 |
|------|---------|---------|
| Threads_connected 突增 | 应用连接池配置不当 | 检查连接来源IP分布 |
| 大量 Sleep 状态 | 连接未正确关闭 | 检查应用代码 |
| 大量 Query 状态 | 慢查询堆积 | SHOW FULL PROCESSLIST |
| 特定用户连接多 | 该应用连接池溢出 | 按用户统计 |
| 认证失败增多 | 密码错误/账号锁定 | 查看错误日志 |

> 注：本技能不执行 wait_timeout / max_connections 等参数修改，也不执行 KILL 连接操作；如需处置，由运维在合规变更工具中按需执行。

## 异常处理
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败整体返回明确的连接错误信息，不输出数据库原始异常堆栈。
