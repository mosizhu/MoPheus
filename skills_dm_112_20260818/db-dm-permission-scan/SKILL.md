---


name: "db-dm-permission-scan"
description: "达梦账号权限与安全基线扫描技能。核心能力：查询DBA_SYS_PRIVS、DBA_TAB_PRIVS、DBA_ROLE_PRIVS、DBA_USERS，检查SYSDBA访问、过度授权账户、PUBLIC角色授予、DBA角色分配、三权分立合规。适用场景：账号权限审计、安全基线检查、权限越权筛查、合规预检。禁用场景：不创建/删除账号、不修改权限、不锁定解锁账号。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦数据库实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦 账号权限与安全基线扫描

扫描达梦数据库账号权限与安全基线，检查SYSDBA访问、过度授权、三权分立合规，输出越权风险清单。

## 核心能力
- 查询系统权限（DBA_SYS_PRIVS）、对象权限（DBA_TAB_PRIVS）、角色权限（DBA_ROLE_PRIVS）
- 检查SYSDBA/SYS审计员/SYS安全员访问
- 检查过度授权账户
- 检查PUBLIC角色授予
- 检查DBA角色分配
- 三权分立合规检查

## 适用场景
- 账号权限审计
- 安全基线检查
- 权限越权筛查
- 合规预检（等保测评）

## 禁用场景
- 不创建/删除账号
- 不修改权限
- 不锁定解锁账号
- 不检查SSL配置（移交ssl-check技能）
- 不查看/修改审计日志配置（移交log-audit-show技能）
- 自包含、单一职责

## 查询用户与系统权限

```sql
-- 查询所有用户与状态
SELECT USERNAME,
       ACCOUNT_STATUS,
       DEFAULT_TABLESPACE,
       TEMPORARY_TABLESPACE,
       CREATED,
       LOCK_DATE,
       EXPIRY_DATE
  FROM DBA_USERS
 ORDER BY USERNAME;

-- 查询用户系统权限
SELECT GRANTEE,
       PRIVILEGE,
       ADMIN_OPTION,
       COMMON
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE = UPPER('&username')
 ORDER BY PRIVILEGE;

-- 查询所有拥有高权系统权限的用户
SELECT GRANTEE,
       PRIVILEGE,
       ADMIN_OPTION
  FROM DBA_SYS_PRIVS
 WHERE PRIVILEGE IN ('SYSDBA', 'DBA', 'SYSOPER')
   OR PRIVILEGE LIKE '%ANY%'
 ORDER BY GRANTEE, PRIVILEGE;
```

## 查询对象权限与角色权限

```sql
-- 查询对象级权限
SELECT GRANTEE,
       OWNER,
       TABLE_NAME,
       PRIVILEGE,
       GRANTABLE
  FROM DBA_TAB_PRIVS
 WHERE GRANTEE = UPPER('&username')
 ORDER BY OWNER, TABLE_NAME, PRIVILEGE;

-- 查询角色分配
SELECT GRANTEE,
       GRANTED_ROLE,
       ADMIN_OPTION,
       DEFAULT_ROLE
  FROM DBA_ROLE_PRIVS
 ORDER BY GRANTEE;

-- 查询角色拥有的权限
SELECT ROLE,
       PRIVILEGE,
       ADMIN_OPTION
  FROM ROLE_SYS_PRIVS
 ORDER BY ROLE, PRIVILEGE;
```

## SYSDBA与三权分立检查

```sql
-- 查询SYSDBA角色拥有者
SELECT GRANTEE,
       GRANTED_ROLE
  FROM DBA_ROLE_PRIVS
 WHERE GRANTED_ROLE IN ('SYSDBA', 'DBA', 'SYSOPER', 'SYSSSO', 'SYSAUDITOR')
 ORDER BY GRANTEE;

-- 三权分立角色检查
-- 达梦三权分立: SYSDBA(数据库管理员), SYSSSO(安全员), SYSAUDITOR(审计员)
SELECT USERNAME,
       ACCOUNT_STATUS
  FROM DBA_USERS
 WHERE USERNAME IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR');

-- 检查是否有非三权用户的DBA权限
SELECT GRANTEE
  FROM DBA_ROLE_PRIVS
 WHERE GRANTED_ROLE = 'DBA'
   AND GRANTEE NOT IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR');
```

## PUBLIC角色与过度授权检查

```sql
-- 查询PUBLIC角色拥有的权限
SELECT PRIVILEGE,
       OWNER,
       TABLE_NAME
  FROM DBA_TAB_PRIVS
 WHERE GRANTEE = 'PUBLIC'
 ORDER BY OWNER, TABLE_NAME;

-- 检查PUBLIC系统权限
SELECT PRIVILEGE
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE = 'PUBLIC';

-- 检查拥有UNLIMITED TABLESPACE的用户
SELECT GRANTEE,
       PRIVILEGE
  FROM DBA_SYS_PRIVS
 WHERE PRIVILEGE = 'UNLIMITED TABLESPACE';

-- 检查直接GRANT到用户的ANY权限（应通过角色管理）
SELECT GRANTEE,
       PRIVILEGE
  FROM DBA_SYS_PRIVS
 WHERE PRIVILEGE LIKE '%ANY%'
   AND GRANTEE NOT IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR', 'PUBLIC')
 ORDER BY GRANTEE;
```

## 安全基线检查

```sql
-- 检查默认密码用户（达梦默认用户列表）
SELECT USERNAME,
       ACCOUNT_STATUS,
       DEFAULT_TABLESPACE
  FROM DBA_USERS
 WHERE USERNAME IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR')
   AND ACCOUNT_STATUS = 'OPEN';

-- 检查使用默认表空间SYSTEM的用户
SELECT USERNAME,
       DEFAULT_TABLESPACE
  FROM DBA_USERS
 WHERE DEFAULT_TABLESPACE = 'SYSTEM'
   AND USERNAME NOT IN ('SYS', 'SYSDBA');

-- 检查使用TEMP临时表空间的用户
SELECT USERNAME,
       TEMPORARY_TABLESPACE
  FROM DBA_USERS
 WHERE TEMPORARY_TABLESPACE <> 'TEMP';
```

## 安全基线检查清单

1. 确认SYSDBA/DBA角色仅授予三权用户
2. 确认无业务用户拥有ANY权限
3. 确认PUBLIC角色无危险权限
4. 确认非系统用户未使用SYSTEM表空间
5. 确认三权分立角色分离（SYSDBA/SYSSSO/SYSAUDITOR）
6. 确认无过度授权账户（最小权限原则）
