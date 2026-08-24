---
name: "db-mysql-port-check"
description: "MySQL端口开放与连接来源校验（纯只读）技能。核心能力：查询监听端口、绑定地址、skip_networking、连接来源IP分布、账号主机绑定（%通配符）、异常/远程root连接。适用场景：端口安全检查、连接来源审计、防火墙策略验证、异常IP检测。禁用场景：不修改防火墙规则、不关闭端口、不修改MySQL端口配置、不阻断连接（safe_level=query，仅只读查询，不执行任何写操作）。"
version: "v1.0.0"
tags: db-security
params:
  - name: instance_host
    type: string
    required: true
    default: ""
    desc: 目标 MySQL 实例地址（host:port）
  - name: instance_port
    type: integer
    required: false
    default: 3306
    desc: MySQL 实例端口
  - name: check_type
    type: string
    required: false
    default: ""
    desc: 检查类型：port/listen/connection_source（可选，为空则全量）
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 端口开放与连接来源校验

> 单一职责：对 MySQL 端口安全状态与连接来源执行纯只读检查，识别异常 IP 与高危连接方式。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 校验监听端口、绑定地址、skip_networking，审计连接来源 IP 与账号主机绑定（%通配符），检测远程 root 等高风险连接。

## 适用场景
- 端口安全检查、连接来源审计、防火墙策略验证、异常 IP 检测。

## 禁用场景 / 安全边界
- 不修改操作系统防火墙规则、不关闭端口、不修改 MySQL 端口配置、不执行连接阻断。
- 仅只读查询；不执行任何写操作；不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化只读步骤）
1. 查询监听端口、绑定地址、skip_networking。
2. 审计当前连接来源 IP 分布与账号。
3. 检查账号主机绑定（%通配符）与远程 root 连接。
4. 结构化输出端口安全检查报告。

## 端口与监听状态查询
```sql
SHOW VARIABLES LIKE 'port';
SHOW VARIABLES LIKE 'bind_address';
SHOW VARIABLES LIKE 'skip_networking';
SHOW VARIABLES LIKE 'have_ssl';
SHOW VARIABLES LIKE 'require_secure_transport';
```

## 连接来源IP审计
```sql
SELECT SUBSTRING_INDEX(host, ':', 1) AS client_ip,
    COUNT(*) AS connection_count,
    GROUP_CONCAT(DISTINCT user) AS users
FROM information_schema.processlist
WHERE command != 'Daemon'
GROUP BY client_ip
ORDER BY connection_count DESC;

-- 远程 root 连接（高风险）
SELECT id, user, host, db, command, time, state
FROM information_schema.processlist
WHERE user = 'root'
  AND host NOT LIKE 'localhost%' AND host NOT LIKE '127.0.0.1%' AND host NOT LIKE '::1%';
```

## 账户主机绑定检查
```sql
SELECT user, host,
    CASE
        WHEN host = '%' THEN '高风险：允许任意主机'
        WHEN host LIKE '192.168.%' THEN '中风险：网段范围'
        WHEN host = 'localhost' THEN '低风险：仅本地'
        ELSE '需评估'
    END AS risk_level
FROM mysql.user
ORDER BY risk_level DESC, user;
```

## 异常处理
- 查询失败时捕获异常，提示检查实例连接与查看权限，不向上抛出原始堆栈。

## 输出格式
- 结构化输出：监听状态 + 连接来源分布 + 风险发现（异常 IP / 远程 root / %通配符账号）。
