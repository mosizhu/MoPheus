---


name: "db-dm-user-list"
description: "达梦用户列表查询技能。核心能力：查询DBA_USERS、DBA_ROLES、DBA_ROLE_PRIVS，列出所有用户、账户状态（OPEN/LOCKED/EXPIRED）、默认表空间、角色成员关系。适用场景：账号盘点、权限概览、安全审计前置信息收集、离职账号核查。禁用场景：不创建/修改/删除用户、不修改权限、不锁定或解锁账号。"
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
# 达梦 用户列表查询

列出达梦数据库全部用户账号、账户状态、默认表空间、角色成员关系与权限摘要。

## 核心能力
- 查询DBA_USERS全部用户与状态
- 查询DBA_ROLES角色列表
- 查询DBA_ROLE_PRIVS角色成员关系
- 查询账户状态（OPEN/LOCKED/EXPIRED）
- 查询默认表空间与Profile

## 适用场景
- 账号盘点
- 权限概览
- 安全审计前置信息收集
- 离职账号核查
- 账号生命周期管理前现状摸底

## 禁用场景
- 不创建/修改/删除用户
- 不修改权限
- 不锁定或解锁账号
- 不展示密码哈希明文
- 仅查询DBA视图，纯只读
- 自包含、单一职责

## 查询全部用户

```sql
-- 查询所有用户账号与状态
SELECT USERNAME,
       ACCOUNT_STATUS,
       DEFAULT_TABLESPACE,
       TEMPORARY_TABLESPACE,
       CREATED,
       LOCK_DATE,
       EXPIRY_DATE,
       PROFILE
  FROM DBA_USERS
 ORDER BY USERNAME;

-- 按账户状态分组统计
SELECT ACCOUNT_STATUS,
       COUNT(*) AS USER_COUNT
  FROM DBA_USERS
 GROUP BY ACCOUNT_STATUS
 ORDER BY USER_COUNT DESC;

-- 状态说明:
-- OPEN:       正常开放
-- LOCKED:     被锁定
-- EXPIRED:    密码过期
-- EXPIRED(GRACE): 密码宽限期
-- LOCKED(TIMED): 临时锁定
```

## 按条件过滤用户

```sql
-- 按用户名过滤
SELECT USERNAME,
       ACCOUNT_STATUS,
       DEFAULT_TABLESPACE,
       PROFILE
  FROM DBA_USERS
 WHERE USERNAME LIKE UPPER('%&keyword%')
 ORDER BY USERNAME;

-- 查询已锁定用户
SELECT USERNAME,
       ACCOUNT_STATUS,
       LOCK_DATE,
       PROFILE
  FROM DBA_USERS
 WHERE ACCOUNT_STATUS LIKE '%LOCKED%'
 ORDER BY LOCK_DATE DESC;

-- 查询已过期用户
SELECT USERNAME,
       ACCOUNT_STATUS,
       EXPIRY_DATE
  FROM DBA_USERS
 WHERE ACCOUNT_STATUS LIKE '%EXPIRED%'
    OR EXPIRY_DATE < SYSDATE
 ORDER BY EXPIRY_DATE;

-- 查询非系统用户
SELECT USERNAME,
       ACCOUNT_STATUS,
       DEFAULT_TABLESPACE,
       CREATED
  FROM DBA_USERS
 WHERE USERNAME NOT IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR')
 ORDER BY CREATED DESC;
```

## 查询角色与角色成员关系

```sql
-- 查询所有角色
SELECT ROLE,
       ROLE_ID,
       AUTHENTICATION
  FROM DBA_ROLES
 ORDER BY ROLE;

-- 查询用户角色分配关系
SELECT GRANTEE AS USERNAME,
       GRANTED_ROLE,
       ADMIN_OPTION,
       DEFAULT_ROLE
  FROM DBA_ROLE_PRIVS
 ORDER BY GRANTEE, GRANTED_ROLE;

-- 查询指定用户的角色
SELECT GRANTED_ROLE,
       ADMIN_OPTION,
       DEFAULT_ROLE
  FROM DBA_ROLE_PRIVS
 WHERE GRANTEE = UPPER('&username')
 ORDER BY GRANTED_ROLE;
```

## 查询用户权限摘要

```sql
-- 查询用户系统权限摘要
SELECT GRANTEE AS USERNAME,
       COUNT(*) AS SYS_PRIV_COUNT
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE NOT IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR', 'PUBLIC')
 GROUP BY GRANTEE
 ORDER BY SYS_PRIV_COUNT DESC;

-- 查询用户对象权限摘要
SELECT GRANTEE AS USERNAME,
       COUNT(*) AS OBJ_PRIV_COUNT
  FROM DBA_TAB_PRIVS
 WHERE GRANTEE NOT IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR', 'PUBLIC')
 GROUP BY GRANTEE
 ORDER BY OBJ_PRIV_COUNT DESC;

-- 查询三权分立角色拥有者
SELECT GRANTEE,
       GRANTED_ROLE
  FROM DBA_ROLE_PRIVS
 WHERE GRANTED_ROLE IN ('SYSDBA', 'SYSSSO', 'SYSAUDITOR')
 ORDER BY GRANTED_ROLE, GRANTEE;
```

## 查询用户表空间配额

```sql
-- 查询用户默认表空间
SELECT USERNAME,
       DEFAULT_TABLESPACE,
       TEMPORARY_TABLESPACE,
       PROFILE
  FROM DBA_USERS
 ORDER BY DEFAULT_TABLESPACE, USERNAME;

-- 查询表空间配额
SELECT TABLESPACE_NAME,
       USERNAME,
       BYTES/1024/1024 AS USED_MB,
       MAX_BYTES/1024/1024 AS QUOTA_MB,
       MAX_BYTES = -1 AS UNLIMITED
  FROM DBA_TS_QUOTAS
 ORDER BY TABLESPACE_NAME, USERNAME;
```

## 用户盘点检查清单

1. 确认无异常锁定或过期账户
2. 确认三权分立角色未混授
3. 确认非系统用户使用非SYSTEM表空间
4. 确认离职用户已禁用或删除
5. 确认用户表空间配额合理
6. 确认Profile分配正确
