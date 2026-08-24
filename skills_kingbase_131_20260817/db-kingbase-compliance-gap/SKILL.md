---
name: "db-kingbase-compliance-gap"
description: "Kingbase等保2.0/GDPR/PIPL合规差距分析技能。核心能力：按所选标准对实例执行安全基线核查，输出安全基线清单、差距分析表、整改方案、合规对照表。适用场景：等保2.0三级测评预检、GDPR/PIPL个人信息保护合规自查、监管审计准备。禁用场景：不修改任何配置与账号，仅产出检查命令与报告。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "compliance_std"
    type: "string"
    required: false
    default: "all"
    desc: "合规标准：dengbao/gdpr/pipl/all"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 等保2.0/GDPR/PIPL 合规差距分析

> 按所选标准对 Kingbase 实例执行安全基线核查，输出安全基线清单、差距分析表、整改方案、合规对照表。仅产出检查命令与报告，不修改任何配置。

---

## 一、合规检查推理框架

```
需要合规检查
        |
    确定合规标准
    /     |     \
  等保2.0  GDPR  PIPL
  |        |      |
身份鉴别  数据主体权利  个人信息保护
访问控制  数据跨境传输  数据去标识化
安全审计  删除权/被遗忘权  最小化原则
入侵防范  数据泄露通知  隐私影响评估
数据完整性  数据处理合法性  数据出境
  |
输出差距分析表 + 整改方案
```

### 1.1 等保2.0三级安全基线清单

| 检查项 | 检查方式 | 合规要求 | 对应控制点 |
|--------|----------|----------|------------|
| 身份鉴别 | 密码策略查询 | 密码长度≥8, 含大小写数字特殊字符 | 8.1.4.1 |
| 登录失败 | failed_login_attempts | 5次失败锁定 | 8.1.4.1-c |
| 密码定期更换 | PASSWORD_LIFE_TIME | 90天更换 | 8.1.4.1-d |
| 访问控制 | 权限扫描 | 最小权限, 无SUPERUSER滥用 | 8.1.4.2 |
| 安全审计 | 审计配置查询 | 记录重要操作 | 8.1.4.3 |
| 传输加密 | SSL配置检查 | 传输层加密 | 8.1.2.2 |
| 入侵防范 | 端口/绑定检查 | 非默认端口, 限制IP | 8.1.2.4 |
| 数据备份 | 备份策略检查 | 定期全量+增量 | 8.1.5.1 |

---

## 二、等保2.0合规检查SQL

### 2.1 身份鉴别检查

```sql
-- 密码策略检查
SELECT
    name, setting, short_desc
FROM sys_settings
WHERE name IN (
    'password_encryption',
    'password_reuse_max',
    'password_reuse_time'
)
ORDER BY name;

-- 查询密码策略扩展配置
SELECT * FROM sys_password_history;
SELECT * FROM sys_security_policy;

-- 检查空密码和弱密码账号
SELECT
    rolname,
    rolcanlogin,
    CASE WHEN rolpassword = '' OR rolpassword IS NULL THEN '空密码'
         WHEN rolpassword LIKE 'md5%' THEN 'MD5加密'
         WHEN rolpassword LIKE 'SCRAM%' THEN 'SCRAM加密'
         ELSE '其他'
    END AS password_type
FROM sys_authid
WHERE rolcanlogin = true
ORDER BY rolname;
```

### 2.2 访问控制检查

```sql
-- 检查超级用户
SELECT rolname FROM sys_roles WHERE rolsuper = true;

-- 检查有CREATEROLE权限的角色
SELECT rolname FROM sys_roles WHERE rolcreaterole = true;

-- 检查有REPLICATION权限的角色
SELECT rolname FROM sys_roles WHERE rolreplication = true;

-- 检查BYPASSRLS权限
SELECT rolname FROM sys_roles WHERE rolbypassrls = true;

-- 检查PUBLIC角色权限
SELECT
    n.nspname AS schema_name,
    c.relname AS table_name,
    array_agg(privilege_type) AS privileges
FROM information_schema.role_table_grants g
JOIN sys_class c ON c.relname = g.table_name
JOIN sys_namespace n ON n.oid = c.relnamespace
WHERE g.grantee = 'PUBLIC'
GROUP BY n.nspname, c.relname;
```

### 2.3 安全审计检查

```sql
-- 检查审计相关参数
SELECT
    name, setting, context, short_desc
FROM sys_settings
WHERE name LIKE '%audit%' OR name LIKE '%log%'
ORDER BY name;

-- 检查日志记录级别
SHOW log_connections;
SHOW log_disconnections;
SHOW log_statement;
SHOW log_min_duration_statement;

-- 检查审计插件状态（sysaudit）
SELECT * FROM sys_audit WHERE obj_name IS NOT NULL LIMIT 10;
```

### 2.4 传输加密检查

```sql
-- SSL配置检查
SELECT name, setting FROM sys_settings WHERE name LIKE 'ssl%' ORDER BY name;

-- 检查sys_hba.conf认证方式
SELECT line_number, type, database, user_name, address, auth_method
FROM sys_hba_file_rules
ORDER BY line_number;
```

### 2.5 入侵防范检查

```sql
-- 端口检查
SHOW port;
SHOW listen_addresses;

-- 检查远程连接
SELECT client_addr, count(*) FROM sys_stat_activity
WHERE client_addr IS NOT NULL
GROUP BY client_addr ORDER BY count(*) DESC;
```

---

## 三、GDPR合规检查

| GDPR条款 | 检查项 | 检查方式 | 合规要求 |
|----------|--------|----------|----------|
| Art.5 | 数据最小化 | PII字段盘点 | 仅收集必要数据 |
| Art.7 | 同意管理 | 数据处理合法性 | 有明确同意记录 |
| Art.15-17 | 访问/删除权 | 被遗忘权实现 | 支持数据删除 |
| Art.25 | 隐私设计 | 列级权限/RLS | 默认最小权限 |
| Art.32 | 安全处理 | 加密/访问控制 | 传输+存储加密 |
| Art.33-34 | 泄露通知 | 审计日志 | 可追溯数据访问 |
| Art.44-50 | 数据出境 | 数据本地化 | 跨境传输合规 |

### GDPR PII字段识别

```sql
-- 识别可能的PII字段
SELECT
    t.table_schema,
    t.table_name,
    t.column_name,
    t.data_type,
    CASE
        WHEN t.column_name ~* '(name|phone|email|idcard|id_card|passport|address|birth|gender|nation|health|salary)'
        THEN '疑似PII'
        ELSE '普通'
    END AS pii_flag
FROM information_schema.columns t
WHERE t.table_schema NOT IN ('sys_catalog','information_schema','sys')
ORDER BY pii_flag DESC, t.table_schema, t.table_name;
```

---

## 四、PIPL合规检查

| PIPL条款 | 检查项 | 检查方式 | 合规要求 |
|----------|--------|----------|----------|
| 第6条 | 处理目的明确 | 数据字典梳理 | 目的限定 |
| 第8条 | 最小必要原则 | PII字段盘点 | 不超范围收集 |
| 第9条 | 知情同意 | 数据来源记录 | 有同意凭证 |
| 第24条 | 安全保障 | 加密/脱敏/访问控制 | 传输+存储安全 |
| 第47条 | 个人信息跨境 | 数据出境评估 | 跨境前需评估 |
| 第51条 | 个人信息保护影响评估 | PIA报告 | 定期评估 |

---

## 五、差距分析表模板

| 合规标准 | 控制点 | 检查项 | 当前状态 | 差距 | 整改方案 | 优先级 |
|----------|--------|--------|----------|------|----------|--------|
| 等保2.0 | 8.1.4.1 | 密码策略 | 通过/不通过 | 描述 | 方案描述 | 高/中/低 |

---

## 六、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-compliance-gap:
- "等保" / "等保2.0" / "三级测评" / "合规检查"
- "GDPR" / "PIPL" / "个人信息保护" / "数据出境"
- "安全基线" / "合规审计" / "监管审计"
- "差距分析" / "整改方案" / "安全整改"
```
