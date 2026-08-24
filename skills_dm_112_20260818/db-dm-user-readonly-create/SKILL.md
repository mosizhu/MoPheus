---


name: "db-dm-user-readonly-create"
description: "达梦只读运维账号快速创建技能。核心能力：CREATE USER + GRANT SELECT，无写权限、无DDL权限、无SYSDBA。包含表空间配额、Profile分配、回滚（DROP USER）。适用场景：监控系统只读账号开通、审计账号开通、第三方只读数据接入、数据分析只读账号。禁用场景：不赋予SYSDBA/SYSOPER等高危权限、不授予INSERT/UPDATE/DELETE/DDL权限。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦数据库实例地址（host:port）"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦 只读运维账号快速创建

创建仅具SELECT权限的运维账号，默认无写权限、无DDL权限、无SYSDBA权限，适合监控/审计/第三方只读接入。

## 核心能力
- CREATE USER创建只读账号
- GRANT SELECT授予只读权限
- 表空间配额分配（0配额防止写入）
- Profile分配与密码策略校验
- 回滚方案（DROP USER）

## 适用场景
- 监控系统只读账号开通
- 审计账号开通
- 第三方只读数据接入
- 数据分析只读账号

## 禁用场景
- 不赋予SYSDBA/SYSOPER等高危权限
- 不授予INSERT/UPDATE/DELETE/DDL权限
- 不修改或删除已有账号
- 不创建DML账号（归user-common-create技能）
- 变更可回滚（DROP USER）
- 自包含、单一职责

## 创建前信息收集

```sql
-- 查询可用表空间
SELECT TABLESPACE_NAME,
       STATUS,
       CONTENTS
  FROM DBA_TABLESPACES
 WHERE STATUS = 'ONLINE'
 ORDER BY TABLESPACE_NAME;

-- 查询可用Profile
SELECT DISTINCT PROFILE
  FROM DBA_PROFILES
 ORDER BY PROFILE;

-- 查询Schema列表（确定授权范围）
SELECT USERNAME
  FROM DBA_USERS
 WHERE USERNAME NOT IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR')
 ORDER BY USERNAME;

-- 查询密码策略（确保密码合规）
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('PWD_POLICY', 'MIN_PWD_LEN')
 ORDER BY PARA_NAME;
```

## 创建只读账号

```sql
-- 步骤1: 创建用户
-- CREATE USER readonly_user IDENTIFIED BY "ComplexPwd123"
--   DEFAULT TABLESPACE USERS
--   TEMPORARY TABLESPACE TEMP
--   PROFILE DEFAULT;

-- 步骤2: 授予连接权限
-- GRANT CREATE SESSION TO readonly_user;

-- 步骤3: 授予只读权限（按Schema批量授权）
-- 生成批量GRANT SELECT语句
SELECT 'GRANT SELECT ON ' || OWNER || '.' || TABLE_NAME ||
       ' TO readonly_user;' AS GRANT_SQL
  FROM DBA_TABLES
 WHERE OWNER = UPPER('&schema_name')
 ORDER BY TABLE_NAME;

-- 步骤4: 设置表空间配额为0（防止写入）
-- ALTER USER readonly_user QUOTA 0 ON USERS;
```

## 验证账号权限

```sql
-- 验证用户创建成功
SELECT USERNAME,
       ACCOUNT_STATUS,
       DEFAULT_TABLESPACE,
       PROFILE
  FROM DBA_USERS
 WHERE USERNAME = UPPER('readonly_user');

-- 验证用户权限（应只有SELECT和CREATE SESSION）
SELECT GRANTEE,
       PRIVILEGE,
       ADMIN_OPTION
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE = 'READONLY_USER';

SELECT GRANTEE,
       OWNER,
       TABLE_NAME,
       PRIVILEGE
  FROM DBA_TAB_PRIVS
 WHERE GRANTEE = 'READONLY_USER'
 ORDER BY OWNER, TABLE_NAME, PRIVILEGE;

-- 验证无写权限
SELECT GRANTEE,
       PRIVILEGE
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE = 'READONLY_USER'
   AND PRIVILEGE IN ('INSERT ANY TABLE', 'UPDATE ANY TABLE',
                     'DELETE ANY TABLE', 'DBA', 'SYSDBA');
-- 期望结果: 无记录返回
```

## 回滚方案

```sql
-- 回滚: 删除只读账号
-- DROP USER readonly_user CASCADE;

-- 查询用户权限以便确认删除范围
SELECT GRANTEE,
       PRIVILEGE
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE = 'READONLY_USER';

-- 查询用户的对象（确认无依赖对象）
SELECT OBJECT_NAME, OBJECT_TYPE
  FROM DBA_OBJECTS
 WHERE OWNER = 'READONLY_USER';

-- 确认安全后执行删除
-- DROP USER readonly_user CASCADE;
```

## 只读账号检查清单

1. 确认账号状态为OPEN
2. 确认仅有CREATE SESSION和SELECT权限
3. 确认无INSERT/UPDATE/DELETE/DDL权限
4. 确认无SYSDBA/DBA角色
5. 确认表空间配额为0
6. 确认密码符合密码策略
7. 确认回滚SQL已保存
