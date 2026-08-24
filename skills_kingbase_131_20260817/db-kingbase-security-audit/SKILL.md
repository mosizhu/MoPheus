---
name: "db-kingbase-security-audit"
description: "Kingbase安全基线审计技能。核心能力：安全配置检查、认证方式审计、权限合规扫描、审计日志分析、加密配置评估。适用场景：安全合规检查、等保测评、安全基线评估、安全事件审计。禁用场景：不修改安全配置（仅输出审计报告）。"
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
  - name: "audit_scope"
    type: "string"
    required: false
    default: "all"
    desc: "审计范围：auth/permission/config/audit_log/all"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 安全基线审计技能

> 负责Kingbase数据库安全基线审计：安全配置检查、认证方式审计、权限合规扫描、审计日志分析。

---

## 〇、Kingbase配置文件命名说明

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 认证配置文件 | `sys_hba.conf` | ~~`pg_hba.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

> 安全配置主要在`sys_hba.conf`（认证方式）和`kingbase.conf`（SSL等）中进行设置。

---

## 一、推理框架：安全审计决策链

```
安全审计需求
    |
    v
[步骤1] 范围确认
    | auth / permission / config / audit
    v
[步骤2] 采集基线
    | 系统视图查询
    v
[步骤3] 基线对比
    | vs 安全标准
    v
[步骤4] 输出报告
    | 风险等级 + 整改建议
```

---

## 二、认证配置审计

### 2.1 认证方式查询

```sql
-- 当前生效的认证配置（视图层）
SELECT datname, datdba::regrole, datacl
FROM sys_database
WHERE datname NOT IN ('template0', 'template1')
ORDER BY datname;

-- 角色属性审计
SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb,
       rolcanlogin, rolreplication, rolbypassrls,
       rolconnlimit, rolvaliduntil
FROM sys_roles
WHERE rolcanlogin = true
ORDER BY rolname;
```

### 2.2 密码策略审计

```sql
-- 密码有效期检查
SELECT rolname, rolvaliduntil,
       CASE
         WHEN rolvaliduntil IS NULL THEN '永不过期（风险）'
         WHEN rolvaliduntil < current_timestamp THEN '已过期'
         WHEN rolvaliduntil < current_timestamp + interval '7 days' THEN '即将过期（7天内）'
         ELSE '正常'
       END AS password_status
FROM sys_roles
WHERE rolcanlogin = true
ORDER BY rolvaliduntil NULLS FIRST;

-- 密码加密方式
SELECT rolname,
       CASE
         WHEN rolpassword IS NULL THEN '无密码'
         WHEN rolpassword LIKE 'SCRAM%' THEN 'SCRAM（推荐）'
         WHEN rolpassword LIKE 'md5%' THEN 'md5（弱）'
         ELSE '其他'
       END AS password_type
FROM sys_roles
WHERE rolcanlogin = true
ORDER BY rolname;
```

### 2.3 sys_hba.conf 审计（OS层）

```sql
-- 查询sys_hba.conf位置
SHOW hba_file;

-- 注意: 实际认证规则在 sys_hba.conf 中
-- 必须OS层审计：
-- cat $(psql -c 'SHOW hba_file' -t)
-- 检查项：
-- 1. 是否允许 trust 认证
-- 2. 是否允许 0.0.0.0/0
-- 3. 是否使用 md5 而非 scram-sha-256
-- 4. 是否对所有用户使用 host all all 0.0.0.0/0 md5
```

---

## 三、权限合规扫描

### 3.1 超级用户审计

```sql
-- 超级用户列表（特权账号）
SELECT rolname, rolsuper, rolcreatedb, rolcreaterole, rolbypassrls
FROM sys_roles
WHERE rolsuper = true
ORDER BY rolname;

-- 风险评估
-- 建议: 超级用户 <= 3个，仅system/sa/sysdba
```

### 3.2 数据库对象权限

```sql
-- 数据库级权限
SELECT datname,
       sys_get_userbyid(datdba) AS owner,
       datacl
FROM sys_database
WHERE datname NOT IN ('template0', 'template1')
ORDER BY datname;

-- Schema权限
SELECT nspname, nspowner::regrole, nspacl
FROM sys_namespace
WHERE nspname NOT LIKE 'sys_%' AND nspname != 'information_schema'
ORDER BY nspname;

-- 公开schema权限
SELECT nspname, nspacl
FROM sys_namespace
WHERE nspname = 'public';
```

### 3.3 表级权限

```sql
-- 异常权限（普通用户拥有OWNER权限）
SELECT c.relname, c.relowner::regrole, c.relacl
FROM sys_class c
JOIN sys_namespace n ON c.relnamespace = n.oid
WHERE n.nspname = 'public'
  AND c.relkind IN ('r', 'v', 'S')  -- table, view, sequence
  AND array_length(c.relacl, 1) > 5  -- 权限条目过多
LIMIT 20;
```

### 3.4 默认权限审计

```sql
-- 默认权限设置
SELECT rolname, defaclobjtype, defaclnamespace::regnamespace, defaclacl
FROM sys_default_acl
JOIN sys_roles ON sys_default_acl.defaclrole = sys_roles.oid
ORDER BY rolname;
```

---

## 四、安全配置检查

### 4.1 SSL/TLS配置

```sql
-- SSL配置
SHOW ssl;
SHOW ssl_ca_file;
SHOW ssl_cert_file;
SHOW ssl_key_file;
SHOW ssl_ciphers;
SHOW ssl_prefer_server_ciphers;

-- 建议:
-- ssl = on
-- ssl_ciphers = 'HIGH:MEDIUM:+3DES:!aNULL'
-- ssl_prefer_server_ciphers = on
```

### 4.2 连接安全

```sql
-- 监听地址
SHOW listen_addresses;

-- 建议: 不为 '*'，限定具体IP

-- 最大连接数
SHOW max_connections;

-- 超级用户保留连接
SHOW superuser_reserved_connections;
```

### 4.3 审计日志配置

```sql
-- 审计日志参数
SELECT name, setting FROM sys_settings
WHERE name LIKE 'log_%'
   OR name LIKE 'audit_%'
   OR name = 'logging_collector'
ORDER BY name;

-- 关键检查
-- log_destination = 'csvlog'
-- log_connections = on
-- log_disconnections = on
-- log_statement = 'ddl' 或 'mod' 或 'all'
-- log_min_duration_statement = 1000（记录慢查询）
```

### 4.4 密码加密参数

```sql
-- 密码加密参数
SHOW password_encryption;
-- 建议: scram-sha-256 (V8R6+)

-- 密码强度检查
SHOW min_password_length;  -- 部分版本支持
```

---

## 五、审计日志分析

### 5.1 登录审计

```sql
-- 当前会话
SELECT datname, usename, client_addr, client_port,
       application_name, backend_start, state
FROM sys_stat_activity
WHERE backend_type = 'client backend'
ORDER BY backend_start DESC
LIMIT 50;

-- 历史登录（需开启log_connections并解析日志）
-- OS层: grep "connection authorized" $PGDATA/log/*.log
```

### 5.2 DDL审计

```sql
-- 当前DDL活动
SELECT datname, usename, query
FROM sys_stat_activity
WHERE query ~* 'create|alter|drop'
  AND state = 'active'
ORDER BY query_start;

-- 历史DDL（需开启log_statement='ddl'）
-- OS层: grep -i "statement:" $PGDATA/log/*.log | grep -i "create\|alter\|drop"
```

### 5.3 权限变更审计

```sql
-- 近期权限变更（需开启log_statement='mod'）
-- OS层: grep "GRANT\|REVOKE" $PGDATA/log/*.log

-- 当前活动权限变更
SELECT datname, usename, query
FROM sys_stat_activity
WHERE query ~* '(grant|revoke)'
  AND state = 'active';
```

### 5.4 异常访问审计

```sql
-- 来自非常用IP的连接
SELECT client_addr, count(*) AS conn_count, count(DISTINCT usename) AS user_count
FROM sys_stat_activity
WHERE client_addr IS NOT NULL
GROUP BY client_addr
ORDER BY conn_count DESC;

-- 失败登录（需开启log_connections）
-- OS层: grep "authentication failed" $PGDATA/log/*.log
```

---

## 六、风险评估矩阵

| 检查项 | 高风险 | 中风险 | 低风险 |
|-------|-------|-------|-------|
| 认证方式 | trust任意IP | md5 | scram-sha-256 |
| 超级用户 | >5个 | 3-5个 | 1-3个 |
| 密码策略 | 永不过期 | <90天 | >=90天 |
| 加密方式 | 明文 | md5 | SCRAM |
| SSL | off | 部分连接 | on强制 |
| 审计日志 | off | 仅系统日志 | 完整审计 |
| 网络监听 | 0.0.0.0/0 | 多网卡监听 | 限定IP |
| 默认public权限 | 开放 | 部分 | 受限 |

---

## 七、整改建议（只读建议）

> 本技能为只读审计，安全等级 query，不执行任何配置修改。以下为基于风险等级的整改建议，由 DBA 在维护窗口按变更流程执行。

### 7.1 立即处理（高风险，由 DBA 在运维窗口执行）
- 禁用 trust 认证：编辑 sys_hba.conf，将 trust 改为 scram-sha-256 后 `sys_ctl reload`
- 限制监听地址：在 kingbase.conf 中设置 listen_addresses 为具体 IP，避免 0.0.0.0/0
- 启用 SSL：在 kingbase.conf 中设置 ssl = on

### 7.2 短期处理（中风险）
- 启用审计日志：由 DBA 设置 log_destination = 'csvlog'、log_statement = 'mod'、log_min_duration_statement = 1000 后 reload
- 密码加密升级：设置 password_encryption = 'scram-sha-256' 后要求用户重置密码
- 限制超级用户数量：仅保留 system / sa / sysdba

### 7.3 长期优化
- 实施密码策略：为账号设置 VALID UNTIL 有效期
- 启用行级安全（RLS）：对敏感表评估并启用行级安全策略
- 定期审计：建议每季度执行本技能完整审计

---

## 八、版本兼容性说明

| 项目 | V8R6 | V9 | 说明 |
|-----|-----|----|------|
| sys_hba.conf | 支持 | 支持 | 兼容 |
| SCRAM认证 | 支持 | 增强 | V9更安全 |
| SSL/TLS | 支持 | 增强 | V9更多算法 |
| 行级安全(RLS) | 支持 | 增强 | V9更多特性 |
| 审计日志 | 支持 | 增强 | V9更多选项 |
| 密码策略 | 基础 | 增强 | V9密码复杂度 |

---

## 九、推理总结

本技能聚焦Kingbase安全基线审计。核心能力：

1. **认证审计**：sys_hba.conf、密码策略、加密方式
2. **权限合规**：超级用户、对象权限、默认权限
3. **配置检查**：SSL、监听、审计日志
4. **审计日志分析**：登录、DDL、权限变更、异常访问
5. **整改建议**：基于风险等级的整改方案

**变更能力边界**：
- ✅ 可执行：所有查询、审计、报告生成
- ⚠️ 提供方案：安全配置修改需DBA在维护窗口执行
- ❌ 不直接执行：高风险安全配置修改

> **适用场景**: 等保测评、安全合规、基线检查、安全事件审计
