---
name: "db-kingbase-sqli-guard"
description: "Kingbase SQL注入防护检查与建议技能。检查数据库侧加剧SQL注入危害的配置与权限风险，结合应用层提示给出防护建议。适用场景：SQL注入风险评估；应用上线前安全评审；权限过大整改。禁用场景：不修改应用代码；不执行任何写操作；真实注入利用与漏洞扫描由专业安全工具完成"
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

# Kingbase SQL注入防护检查

## 核心能力

检查数据库侧加剧SQL注入危害的配置与权限风险（危险拼接可利用的权限过大账户、高危函数、危险扩展），结合应用层提示给出预编译/参数化、最小权限、输入校验等防护建议。

## 适用场景

- SQL注入风险评估
- 应用上线前安全评审
- 权限过大整改
- 合规安全加固

## 禁用场景

- 不修改应用代码
- 不执行任何写操作
- 真实注入利用与漏洞扫描由专业安全工具完成

## 检查查询参考

### 1. 高危权限账户检查

```sql
-- 检查SUPERUSER权限账户
SELECT rolname, rolsuper, rolcreaterole, rolcreatedb, rolbypassrls
FROM sys_roles
WHERE rolsuper = true OR rolbypassrls = true;

-- 检查PUBLIC角色权限
SELECT n.nspname, c.relname, c.relkind,
       array_to_string(aclexplode(c.relacl), ', ') as acl
FROM sys_class c
JOIN sys_namespace n ON c.relnamespace = n.oid
WHERE c.relacl::text LIKE '%=r%'  -- PUBLIC有读权限
  AND n.nspname NOT IN ('pg_catalog', 'information_schema', 'sys_catalog');

-- 检查EXECUTE权限
SELECT n.nspname, p.proname,
       array_to_string(aclexplode(p.proacl), ', ') as acl
FROM sys_proc p
JOIN sys_namespace n ON p.pronamespace = n.oid
WHERE p.proacl::text LIKE '%=X%'  -- PUBLIC有EXECUTE权限
  AND n.nspname NOT IN ('pg_catalog', 'information_schema', 'sys_catalog');
```

### 2. 危险函数与扩展检查

```sql
-- 检查已安装扩展
SELECT * FROM sys_extension;

-- 检查PL/Python等危险语言
SELECT lanname FROM sys_language WHERE lanname LIKE 'plpython%';

-- 检查COPY权限（可读写文件系统）
SELECT rolname, array_to_string(rolconfig, ', ') as config
FROM sys_roles
WHERE rolconfig IS NOT NULL;
```

### 3. 连接安全检查

```sql
-- 检查认证方法（sys_hba.conf）
-- cat $KINGBASE_DATA/sys_hba.conf
-- 关注: trust认证（无密码）、MD5 vs SCRAM-SHA-256

SHOW password_encryption;

-- 检查空密码账户
SELECT rolname FROM sys_roles
WHERE rolpassword IS NULL OR rolpassword = '';

-- 检查远程连接配置
SHOW listen_addresses;
SHOW ssl;
```

### 4. 语句日志检查

```sql
-- 检查是否开启语句日志（有助于发现注入尝试）
SHOW log_statement;
SHOW log_min_duration_statement;
```

## 防护建议矩阵

| 检查项 | 风险等级 | 建议 |
|--------|---------|------|
| SUPERUSER应用账号 | 严重 | 降权为普通账号 |
| trust认证 | 严重 | 改为SCRAM-SHA-256 |
| PUBLIC表读权限 | 高 | REVOKE后按需GRANT |
| PUBLIC函数EXECUTE | 高 | REVOKE后按需GRANT |
| 空密码账户 | 严重 | 设置强密码 |
| PL/Python | 高 | 如不需要，DROP LANGUAGE |
| log_statement=none | 中 | 设为'ddl'或'mod' |
| 无SSL连接 | 中 | 启用SSL |

## 应用层防护建议

1. **预编译语句**: 使用参数化查询，禁止字符串拼接SQL
2. **最小权限**: 应用账号仅授予必要的SELECT/INSERT/UPDATE/DELETE
3. **输入校验**: 白名单校验，过滤特殊字符
4. **WAF**: 部署Web应用防火墙拦截SQL注入特征
5. **审计**: 开启log_statement='ddl'记录DDL操作
