---
name: "db-mysql-connection-limit-modify"
description: "MySQL普通连接数限制微调技能（可控轻量变更）。核心能力：调整用户级最大连接数（max_user_connections via ALTER USER）、查看当前用户连接限制与实际连接数、重置用户级连接限制。适用场景：单账号连接数限制、防止应用连接风暴、多租户连接配额管理、异常账号连接数紧急限制。禁用场景：不修改全局max_connections（归db-mysql-config-tune）、不终止已有连接（KILL归运维操作）、不修改认证配置、不修改网络相关参数；仅限用户级连接数限制微调，变更前记录原值以支持回滚。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "action"
    type: "string"
    required: true
    default: ""
    desc: "操作类型：show（查看当前连接限制）/ set（设置用户连接限制）/ reset（重置为无限制0）"
  - name: "username"
    type: "string"
    required: true
    default: ""
    desc: "目标账号用户名（如 app_user）"
  - name: "host_pattern"
    type: "string"
    required: true
    default: ""
    desc: "目标账号主机范围（如 10.0.0.%）"
  - name: "max_connections"
    type: "integer"
    required: false
    default: 100
    desc: "用户级最大连接数上限，action=set时使用，0表示无限制"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-28"
---

# MySQL 用户连接数限制微调

> 单一职责：用户级连接数限制（max_user_connections）查看与调整。可控轻量变更，全程记录原值以支持回滚。自包含、不依赖其他 Skill。

## 核心能力
- 查看用户级连接数限制与当前实际连接数
- 通过 ALTER USER 设置 max_user_connections 限制
- 重置用户级连接限制为无限制（0）
- 不影响已有连接，仅限制后续新连接

## 适用场景
- 单账号连接数限制（防止应用连接风暴）
- 多租户连接配额管理（各租户公平分配连接数）
- 异常账号连接数紧急限制（应用bug导致连接泄漏）
- 按服务等级分配连接配额

## 禁用场景 / 安全边界
- 不修改全局 max_connections（全局连接数调整归 db-mysql-config-tune）
- 不终止已有连接（KILL 操作不属本技能范围）
- 不修改认证配置（密码/认证插件等）
- 不修改网络相关参数（net_read_timeout 等）
- 仅限用户级连接数限制微调，变更前记录原值以支持回滚
- 所有变更操作可追溯、可审计，变更前记录原值以支持回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SHOW STATUS LIKE 'Uptime'` | Uptime > 0 |
| 账号存在 | `SELECT user, host FROM mysql.user WHERE user='<username>' AND host='<host_pattern>';` | 账号存在 |
| 当前限制记录 | `SELECT user, host, max_user_connections FROM mysql.user WHERE user='<username>' AND host='<host_pattern>';` | 记录原值用于回滚 |
| 当前连接数 | `SELECT user, host, COUNT(*) FROM information_schema.processlist WHERE user='<username>' GROUP BY user, host;` | 了解当前连接基线 |
| 新值合理性 | max_connections >= 0 | 值合法（0=无限制） |

## 执行逻辑

### 查看当前连接限制（action=show）
```sql
-- 查看用户级连接限制
SELECT
    user,
    host,
    max_user_connections AS conn_limit,
    account_locked
FROM mysql.user
WHERE user = '<username>' AND host = '<host_pattern>';

-- 查看当前实际连接数
SELECT
    user,
    host,
    COUNT(*) AS current_connections
FROM information_schema.processlist
WHERE user = '<username>'
GROUP BY user, host;

-- 查看全局连接数概况
SHOW STATUS LIKE 'Threads_connected';
SHOW VARIABLES LIKE 'max_connections';
SHOW VARIABLES LIKE 'max_user_connections';
```

### 设置用户连接限制（action=set）
```sql
-- 1. 记录原值
SELECT user, host, max_user_connections FROM mysql.user
WHERE user = '<username>' AND host = '<host_pattern>';

-- 2. 设置用户级最大连接数（如设为100）
ALTER USER '<username>'@'<host_pattern>' WITH MAX_USER_CONNECTIONS 100;

-- 3. 验证
SELECT user, host, max_user_connections FROM mysql.user
WHERE user = '<username>' AND host = '<host_pattern>';
```
**回滚**: `ALTER USER '<username>'@'<host_pattern>' WITH MAX_USER_CONNECTIONS <原值>;`

### 重置为无限制（action=reset）
```sql
-- 1. 记录原值
SELECT user, host, max_user_connections FROM mysql.user
WHERE user = '<username>' AND host = '<host_pattern>';

-- 2. 重置为无限制（0 = 无限制）
ALTER USER '<username>'@'<host_pattern>' WITH MAX_USER_CONNECTIONS 0;

-- 3. 验证
SELECT user, host, max_user_connections FROM mysql.user
WHERE user = '<username>' AND host = '<host_pattern>';
```
**回滚**: `ALTER USER '<username>'@'<host_pattern>' WITH MAX_USER_CONNECTIONS <原值>;`

## 变更后验证
```sql
-- 验证限制已生效
SELECT user, host, max_user_connections FROM mysql.user
WHERE user = '<username>' AND host = '<host_pattern>';

-- 查看当前连接数是否受影响（已有连接不受影响，仅限制新连接）
SELECT user, host, COUNT(*) AS current_connections
FROM information_schema.processlist
WHERE user = '<username>'
GROUP BY user, host;
```

## 异常处理
- 账号不存在时拒绝执行，提示检查用户名和主机范围
- ALTER USER 失败时返回结构化错误信息，不暴露原始报错栈
- 已生效的参数按回滚方案恢复至变更前状态
- 实例连接失败返回明确连接错误信息

## 输出格式
- 结构化输出：账号信息 + 变更前限制 + 变更后限制 + 当前连接数 + 验证结果 + 回滚命令
