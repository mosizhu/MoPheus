---


name: "db-dm-user-common-create"
description: "达梦普通业务账号创建技能。核心能力：CREATE USER + GRANT SELECT/INSERT/UPDATE/DELETE，无DDL权限、无SYSDBA。包含表空间配额、Profile分配、回滚方案。适用场景：新业务接入账号开通、应用服务账号创建。禁用场景：不赋予SYSDBA/SYSOPER等高危权限、不赋予DROP DATABASE等高危权限、不修改或删除已有账号。"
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
# 达梦 普通业务账号创建

创建具备常规DML权限（SELECT/INSERT/UPDATE/DELETE）的业务账号，不含DDL权限与超级权限。

## 核心能力
- CREATE USER创建业务账号
- GRANT SELECT/INSERT/UPDATE/DELETE授予DML权限
- 表空间配额分配
- Profile分配与密码策略校验
- 回滚方案（DROP USER）

## 适用场景
- 新业务接入账号开通
- 应用服务账号创建
- 业务系统数据库账号规范化

## 禁用场景
- 不赋予SYSDBA/SYSOPER等高危权限
- 不赋予DROP DATABASE/TABLE等高危权限
- 不授予DDL权限（CREATE/ALTER/DROP TABLE）
- 不修改或删除已有账号
- 变更可回滚（DROP USER）
- 自包含、单一职责

## 创建前信息收集

```sql
-- 查询可用表空间
SELECT TABLESPACE_NAME,
       STATUS,
       CONTENTS,
       BYTES/1024/1024 AS SIZE_MB
  FROM DBA_TABLESPACES
 WHERE STATUS = 'ONLINE'
   AND CONTENTS = 'PERMANENT'
 ORDER BY TABLESPACE_NAME;

-- 查询可用Profile
SELECT DISTINCT PROFILE
  FROM DBA_PROFILES
 ORDER BY PROFILE;

-- 查询Schema列表（确定授权范围）
SELECT USERNAME,
       DEFAULT_TABLESPACE
  FROM DBA_USERS
 WHERE USERNAME NOT IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR')
 ORDER BY USERNAME;

-- 查询密码策略
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('PWD_POLICY', 'MIN_PWD_LEN')
 ORDER BY PARA_NAME;

-- 查询目标Schema下的表
SELECT TABLE_NAME
  FROM DBA_TABLES
 WHERE OWNER = UPPER('&schema_name')
 ORDER BY TABLE_NAME;
```

## 创建业务账号

```sql
-- 步骤1: 创建用户
-- CREATE USER app_user IDENTIFIED BY "ComplexPwd123"
--   DEFAULT TABLESPACE USERS
--   TEMPORARY TABLESPACE TEMP
--   PROFILE DEFAULT;

-- 步骤2: 授予连接权限
-- GRANT CREATE SESSION TO app_user;

-- 步骤3: 授予表空间配额
-- ALTER USER app_user QUOTA 500M ON USERS;

-- 步骤4: 授予DML权限（按Schema逐表授权）
-- 生成批量GRANT语句
SELECT 'GRANT SELECT, INSERT, UPDATE, DELETE ON ' ||
        OWNER || '.' || TABLE_NAME ||
       ' TO app_user;' AS GRANT_SQL
  FROM DBA_TABLES
 WHERE OWNER = UPPER('&schema_name')
 ORDER BY TABLE_NAME;

-- 步骤5: 授予序列使用权限（如有）
-- GRANT SELECT ON &schema_name..seq_name TO app_user;
```

## 验证账号权限

```sql
-- 验证用户创建成功
SELECT USERNAME,
       ACCOUNT_STATUS,
       DEFAULT_TABLESPACE,
       TEMPORARY_TABLESPACE,
       PROFILE
  FROM DBA_USERS
 WHERE USERNAME = 'APP_USER';

-- 验证系统权限
SELECT GRANTEE,
       PRIVILEGE,
       ADMIN_OPTION
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE = 'APP_USER'
 ORDER BY PRIVILEGE;

-- 验证对象权限（应有SELECT/INSERT/UPDATE/DELETE）
SELECT GRANTEE,
       OWNER,
       TABLE_NAME,
       PRIVILEGE,
       GRANTABLE
  FROM DBA_TAB_PRIVS
 WHERE GRANTEE = 'APP_USER'
 ORDER BY OWNER, TABLE_NAME, PRIVILEGE;

-- 验证无DDL和高危权限
SELECT GRANTEE,
       PRIVILEGE
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE = 'APP_USER'
   AND (PRIVILEGE LIKE '%ANY%' OR PRIVILEGE IN ('DBA', 'SYSDBA', 'SYSOPER'));
-- 期望结果: 无记录返回
```

## 查询表空间配额

```sql
-- 验证表空间配额
SELECT TABLESPACE_NAME,
       USERNAME,
       BYTES/1024/1024 AS USED_MB,
       MAX_BYTES/1024/1024 AS QUOTA_MB,
       CASE WHEN MAX_BYTES = -1 THEN 'UNLIMITED'
            ELSE TO_CHAR(MAX_BYTES/1024/1024) || 'MB'
       END AS QUOTA_DESC
  FROM DBA_TS_QUOTAS
 WHERE USERNAME = 'APP_USER'
 ORDER BY TABLESPACE_NAME;
```

## 回滚方案

```sql
-- 回滚: 撤销所有权限
-- REVOKE CREATE SESSION FROM app_user;
-- 撤销对象权限
SELECT 'REVOKE SELECT, INSERT, UPDATE, DELETE ON ' ||
        OWNER || '.' || TABLE_NAME || ' FROM app_user;' AS REVOKE_SQL
  FROM DBA_TAB_PRIVS
 WHERE GRANTEE = 'APP_USER'
   AND PRIVILEGE = 'SELECT'
 ORDER BY OWNER, TABLE_NAME;

-- 回滚: 删除用户
-- 确认无依赖对象后执行
SELECT OBJECT_NAME, OBJECT_TYPE
  FROM DBA_OBJECTS
 WHERE OWNER = 'APP_USER';

-- 确认安全后执行删除
-- DROP USER app_user CASCADE;
```

## 业务账号检查清单

1. 确认账号状态为OPEN
2. 确认仅有CREATE SESSION和DML权限（SELECT/INSERT/UPDATE/DELETE）
3. 确认无DDL权限（CREATE/ALTER/DROP TABLE）
4. 确认无SYSDBA/DBA角色
5. 确认无ANY权限
6. 确认表空间配额合理（非UNLIMITED）
7. 确认密码符合密码策略
8. 确认回滚SQL已保存
