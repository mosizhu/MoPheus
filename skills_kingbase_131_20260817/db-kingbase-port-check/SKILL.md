---
name: "db-kingbase-port-check"
description: "Kingbase端口开放与连接来源校验技能。核心能力：查询Kingbase监听端口、验证端口开放状态、分析连接来源IP分布、检测异常连接来源。适用场景：端口安全检查、连接来源审计、防火墙策略验证、异常IP检测。禁用场景：不修改防火墙规则、不关闭端口、不阻断连接。"
version: "v1.0.0"
tags:
  - "db-security"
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
  - name: "check_type"
    type: "string"
    required: false
    default: ""
    desc: "检查类型：port/listen/connection_source（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 端口开放与连接来源校验技能

> 负责Kingbase端口安全状态的全景检查：端口监听验证、连接来源审计、异常IP检测。

---

## 一、推理框架：端口安全诊断链

```
需要检查Kingbase端口安全
        |
    检查监听端口
    /           \
  正常          异常
  |             |
检查连接来源  排查端口冲突
    |             |
分析IP分布   检查kingbase.conf配置
    |             |
识别异常IP   检查OS防火墙
    |             |
输出审计报告  给出修复建议
```

### 1.1 端口安全检查清单

| 检查项 | 检查方式 | 安全基线 |
|--------|----------|----------|
| 监听端口 | `SHOW port;` | 54321或非默认端口 |
| 绑定地址 | `SHOW listen_addresses;` | 非*或已限制 |
| 连接来源 | `sys_stat_activity` | 无未授权IP |
| SSL状态 | `SHOW ssl;` | 生产环境建议on |

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 当前连接 | `sys_stat_activity` | 无异常批量连接 |
| 端口配置 | `SHOW port;` | 与预期一致 |
| 绑定地址 | `SHOW listen_addresses;` | 非通配符或已评估 |

### 2.2 端口配置评估与建议

```sql
-- 查看当前端口配置
SHOW port;

-- 查看监听地址配置
SHOW listen_addresses;

-- 查看SSL配置
SHOW ssl;
SHOW ssl_min_protocol_version;

-- 评估是否使用非默认端口（安全建议）
-- 如当前为54321默认端口，建议在安全评估后考虑修改为自定义端口
-- 修改方式：调整kingbase.conf中的port参数，重启生效
```

### 2.3 连接来源安全评估

```sql
-- 分析连接来源IP分布（评估建议）
SELECT 
    client_addr,
    COUNT(*) AS connection_count,
    STRING_AGG(DISTINCT usename, ', ') AS users,
    STRING_AGG(DISTINCT datname, ', ') AS databases
FROM sys_stat_activity
WHERE client_addr IS NOT NULL
GROUP BY client_addr
ORDER BY connection_count DESC;

-- 识别未授权或异常来源IP（需人工确认后处置）
SELECT pid, usename, datname, client_addr, client_port, backend_start, query
FROM sys_stat_activity
WHERE client_addr IS NOT NULL
  AND client_addr NOT IN ('127.0.0.1', '::1');
```

### 2.4 变更后验证
```sql
-- 验证端口配置
SHOW port;
SHOW listen_addresses;

-- 验证SSL状态
SHOW ssl;

-- 验证连接来源分布正常
SELECT client_addr, COUNT(*) FROM sys_stat_activity WHERE client_addr IS NOT NULL GROUP BY client_addr;
```

---

## 三、端口与监听状态查询

```sql
-- 查看Kingbase监听端口
SHOW port;

-- 查看绑定地址
SHOW listen_addresses;

-- 查看是否仅监听本地
SHOW unix_socket_directories;

-- 查看SSL状态
SHOW ssl;
SHOW ssl_ca_file;
SHOW ssl_cert_file;
SHOW ssl_key_file;

-- 查看支持的传输方式
SHOW password_encryption;
```

---

## 四、连接来源IP审计

```sql
-- 查看当前连接的IP来源分布
SELECT 
    COALESCE(client_addr::text, 'local') AS client_ip,
    COUNT(*) AS connection_count,
    STRING_AGG(DISTINCT usename, ', ') AS users,
    STRING_AGG(DISTINCT datname, ', ') AS databases
FROM sys_stat_activity
WHERE backend_type = 'client backend'
GROUP BY client_addr
ORDER BY connection_count DESC;

-- 查看是否有远程超级用户连接（高风险）
SELECT 
    pid, usename, datname, client_addr, client_port, state, query
FROM sys_stat_activity
WHERE usename = 'system' 
  AND client_addr IS NOT NULL
  AND client_addr NOT IN ('127.0.0.1', '::1');

-- 查看特定IP的连接详情
SELECT 
    pid, usename, datname, client_addr, client_port, backend_start, state, query
FROM sys_stat_activity
WHERE client_addr::text LIKE '192.168.1.%';
```

---

## 五、账户主机绑定检查

```sql
-- 查看所有账号的连接来源限制（基于sys_hba.conf评估）
-- 查询具有LOGIN权限的角色
SELECT 
    rolname,
    rolsuper,
    rolcreatedb,
    rolcreaterole,
    CASE 
        WHEN rolsuper THEN '高风险：超级用户'
        WHEN rolcreaterole THEN '中风险：可创建角色'
        ELSE '需评估'
    END AS risk_level
FROM sys_roles
WHERE rolcanlogin
ORDER BY risk_level DESC, rolname;

-- 检查sys_authid中的认证信息
SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb, rolcanlogin
FROM sys_authid
WHERE rolcanlogin;
```

---

## 六、端口占用与连通性检查（OS层）

```bash
# 查看Kingbase进程监听的端口
ss -tlnp | grep kingbase
netstat -tlnp | grep kingbase

# 查看Kingbase端口是否对外暴露（从本机检查）
curl -v telnet://localhost:54321

# 查看防火墙规则（Linux）
iptables -L -n | grep 54321
firewall-cmd --list-ports
```

---

## 七、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-port-check:
- "端口检查" / "端口安全" / "监听端口"
- "连接来源" / "客户端IP" / "访问来源"
- "防火墙" / "网络访问" / "远程连接"
- "异常IP" / "未授权访问"
```
