---


name: "db-dm-permission-design"
description: "达梦三权分立权限设计技能。核心能力：设计三权分立角色（DBA/SSA/AUDITOR）、CREATE ROLE、GRANT/REVOKE、Schema级权限、Oracle兼容角色映射。适用场景：新业务上线权限规划、最小权限整改、角色矩阵设计、三权分立合规整改。禁用场景：不直接修改用户账户生命周期、不授予SYSDBA等高危权限、变更可回滚。"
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
# 达梦 三权分立权限设计

按三权分立原则设计角色矩阵，产出CREATE ROLE/GRANT设计稿，支持Schema级权限，全部可回滚。

## 核心能力
- 设计三权分立角色（SYSDBA/SYSSSO/SYSAUDITOR）
- CREATE ROLE与GRANT/REVOKE设计
- Schema级权限与对象级权限设计
- Oracle兼容角色映射
- 最小权限原则基线对照

## 适用场景
- 新业务上线权限规划
- 最小权限整改
- 角色矩阵设计
- 三权分立合规整改

## 禁用场景
- 不直接修改用户账户生命周期（创建/删除/重置密码由account-manage负责）
- 不授予SYSDBA/SYSOPER等系统角色
- 不授予DBA角色
- 变更仅限角色与角色授权，必须可回滚
- 自包含、单一职责

## 三权分立角色体系

```sql
-- 达梦三权分立体系:
-- SYSDBA:     数据库管理员，负责日常运维、DDL、参数调整
-- SYSSSO:     安全管理员，负责密码策略、权限审批、安全配置
-- SYSAUDITOR: 审计管理员，负责审计策略、审计日志查看

-- 查询三权分立现有角色
SELECT GRANTEE,
       GRANTED_ROLE,
       ADMIN_OPTION
  FROM DBA_ROLE_PRIVS
 WHERE GRANTEE IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR')
 ORDER BY GRANTEE;

-- 查询现有角色列表
SELECT ROLE
  FROM DBA_ROLES
 WHERE ROLE NOT IN ('SYSDBA', 'SYSSSO', 'SYSAUDITOR', 'DBA', 'PUBLIC')
 ORDER BY ROLE;
```

## 角色创建与权限设计

```sql
-- 步骤1: 查询当前Schema与对象（设计前信息收集）
SELECT OWNER, TABLE_NAME
  FROM DBA_TABLES
 WHERE OWNER = UPPER('&schema_name')
 ORDER BY TABLE_NAME;

-- 步骤2: 创建业务角色（仅读取权限）
-- CREATE ROLE role_app_readonly;
-- GRANT SELECT ON &schema_name..table1 TO role_app_readonly;
-- GRANT SELECT ON &schema_name..table2 TO role_app_readonly;

-- 步骤3: 创建业务角色（读写权限）
-- CREATE ROLE role_app_dml;
-- GRANT SELECT, INSERT, UPDATE, DELETE ON &schema_name..table1 TO role_app_dml;
-- GRANT SELECT, INSERT, UPDATE, DELETE ON &schema_name..table2 TO role_app_dml;

-- 步骤4: 将角色授予用户
-- GRANT role_app_readonly TO readonly_user;
-- GRANT role_app_dml TO business_user;
```

## Schema级权限设计

```sql
-- 查询Schema下所有对象
SELECT OBJECT_NAME, OBJECT_TYPE
  FROM DBA_OBJECTS
 WHERE OWNER = UPPER('&schema_name')
   AND OBJECT_TYPE IN ('TABLE', 'VIEW', 'PROCEDURE', 'FUNCTION', 'SEQUENCE')
 ORDER BY OBJECT_TYPE, OBJECT_NAME;

-- Schema级权限批量授予（只读角色）
-- GRANT SELECT ANY TABLE ON SCHEMA &schema_name TO role_readonly;

-- 生成批量授权SQL（只读角色）
SELECT 'GRANT SELECT ON ' || OWNER || '.' || OBJECT_NAME || ' TO role_app_readonly;' AS GRANT_SQL
  FROM DBA_OBJECTS
 WHERE OWNER = UPPER('&schema_name')
   AND OBJECT_TYPE = 'TABLE'
 ORDER BY OBJECT_NAME;

-- 生成批量授权SQL（DML角色）
SELECT 'GRANT SELECT, INSERT, UPDATE, DELETE ON ' ||
        OWNER || '.' || OBJECT_NAME || ' TO role_app_dml;' AS GRANT_SQL
  FROM DBA_OBJECTS
 WHERE OWNER = UPPER('&schema_name')
   AND OBJECT_TYPE = 'TABLE'
 ORDER BY OBJECT_NAME;
```

## Oracle兼容角色映射

```sql
-- Oracle角色到达梦角色的映射参考:
-- Oracle CONNECT角色     -> 达梦: CREATE SESSION权限
-- Oracle RESOURCE角色    -> 达梦: CREATE TABLE/PROCEDURE/SEQUENCE等
-- Oracle DBA角色          -> 达梦: SYSDBA（三权分立，不可直接授予）
-- Oracle自定义角色        -> 达梦: CREATE ROLE + GRANT（兼容）

-- 查询当前兼容模式
SELECT PARA_VALUE AS COMPATIBLE_MODE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'COMPATIBLE_MODE';
-- 2=兼容Oracle模式

-- 达梦与Oracle权限语法差异:
-- Oracle: GRANT SELECT ON SCHEMA schema1 TO role1;
-- 达梦:   GRANT SELECT ON schema1.table1 TO role1; (逐表授权)
```

## 回滚方案

```sql
-- 回滚: 撤销角色授权
-- REVOKE role_app_readonly FROM readonly_user;
-- REVOKE role_app_dml FROM business_user;

-- 回滚: 删除角色
-- DROP ROLE role_app_readonly;
-- DROP ROLE role_app_dml;

-- 生成回滚SQL
SELECT 'REVOKE ' || GRANTED_ROLE || ' FROM ' || GRANTEE || ';' AS REVOKE_SQL
  FROM DBA_ROLE_PRIVS
 WHERE GRANTED_ROLE IN ('ROLE_APP_READONLY', 'ROLE_APP_DML')
 ORDER BY GRANTEE;
```

## 最小权限基线检查

```sql
-- 检查角色拥有的权限是否符合最小权限原则
SELECT GRANTEE,
       PRIVILEGE,
       ADMIN_OPTION
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE IN ('ROLE_APP_READONLY', 'ROLE_APP_DML')
 ORDER BY PRIVILEGE;

-- 检查不应包含的权限
SELECT GRANTEE,
       PRIVILEGE
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE IN ('ROLE_APP_READONLY', 'ROLE_APP_DML')
   AND PRIVILEGE IN ('SYSDBA', 'DBA', 'CREATE ANY TABLE',
                     'DROP ANY TABLE', 'ALTER ANY TABLE');
```

## 权限设计检查清单

1. 确认角色遵循最小权限原则（只读角色无DML/DDL）
2. 确认未授予SYSDBA/DBA等系统角色
3. 确认三权分立角色分离
4. 确认角色名称符合命名规范
5. 确认回滚SQL已保存
6. 确认Schema级权限范围正确
