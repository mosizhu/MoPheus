---


name: "db-dm-role-management"
description: "达梦角色生命周期管理技能（可控轻量变更）。核心能力：CREATE ROLE、GRANT/REVOKE角色权限、角色分配给用户、SET DEFAULT ROLE、激活角色、DROP ROLE，全部可逆可回滚。适用场景：角色体系搭建与维护、角色权限调整、角色分配管理。禁用场景：不授予SYSDBA等高危权限；变更仅限角色与角色授权，必须可回滚。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 角色生命周期管理

对达梦数据库角色执行全生命周期管理：创建、授权、分配、删除，所有操作可回滚。

## 核心能力
- 创建/删除角色（CREATE ROLE / DROP ROLE）
- 角色权限授予/回收（GRANT/REVOKE）
- 角色分配给用户（GRANT role TO user）
- 设置默认角色（ALTER USER DEFAULT ROLE）
- 全流程可回滚

## 适用场景
- 角色体系搭建与维护
- 角色权限调整
- 角色分配给用户
- 最小权限角色矩阵管理

## 禁用场景
- 不授予SYSDBA/SYSOPER等DBA高危权限
- 不操作用户密码与锁定（归account-manage）
- 不修改实例级参数
- 变更仅限角色与角色授权，必须可回滚

## 变更前安全检查清单
1. 确认角色名不与系统角色冲突
2. 记录角色当前权限与分配关系
3. 确认GRANT权限不包含高危系统权限
4. 确认DROP ROLE前已回收所有用户的角色分配
5. 准备回滚SQL语句

## 操作模板

```sql
-- ========== 1. 创建角色 ==========
-- 查询现有角色
SELECT ROLE, PASSWORD_REQUIRED
  FROM DBA_ROLES
 WHERE ROLE NOT IN ('CONNECT','RESOURCE','DBA','PUBLIC');
-- 创建角色
CREATE ROLE &role_name IDENTIFIED BY "&password";
-- 不带密码的角色
-- CREATE ROLE &role_name NOT IDENTIFIED;

-- ========== 2. 角色授权 ==========
-- 授予对象权限给角色
GRANT SELECT, INSERT, UPDATE, DELETE ON &schema.&table TO &role_name;

-- 授予系统权限给角色
GRANT CREATE SESSION, CREATE TABLE TO &role_name;

-- ========== 3. 角色分配给用户 ==========
-- 查询用户当前角色
SELECT GRANTEE, GRANTED_ROLE, ADMIN_OPTION, DEFAULT_ROLE
  FROM DBA_ROLE_PRIVS
 WHERE GRANTEE = UPPER('&username');

-- 分配角色给用户
GRANT &role_name TO &username;

-- 设置默认角色
ALTER USER &username DEFAULT ROLE &role_name;

-- ========== 4. 回收角色权限 ==========
-- 查询角色当前权限
SELECT PRIVILEGE, TABLE_NAME, COLUMN_NAME
  FROM DBA_TAB_PRIVS WHERE GRANTEE = UPPER('&role_name');
SELECT PRIVILEGE, ADMIN_OPTION
  FROM DBA_SYS_PRIVS WHERE GRANTEE = UPPER('&role_name');

-- 回收对象权限
REVOKE INSERT, UPDATE ON &schema.&table FROM &role_name;
-- 回收系统权限
REVOKE CREATE TABLE FROM &role_name;

-- ========== 5. 删除角色 ==========
-- 先回收所有用户的角色分配
SELECT GRANTEE FROM DBA_ROLE_PRIVS WHERE GRANTED_ROLE = UPPER('&role_name');
-- REVOKE &role_name FROM &user1, &user2;
-- 删除角色
DROP ROLE &role_name;
```

## 回滚方案
```sql
-- 创建角色回滚: DROP ROLE &role_name;
-- 授权回滚: REVOKE <privilege> ON <object> FROM &role_name;
-- 角色分配回滚: REVOKE &role_name FROM &username;
-- 设置默认角色回滚: ALTER USER &username DEFAULT ROLE ALL EXCEPT &role_name;
-- 删除角色回滚: 根据权限快照重建角色并重新授权
--   CREATE ROLE &role_name;
--   GRANT <privileges from snapshot> TO &role_name;
--   GRANT &role_name TO <users from snapshot>;
```

## 输出格式
- 角色创建/修改结果：角色名、权限列表、分配关系
- 权限快照：GRANTEE、PRIVILEGE、TABLE_NAME
- 回滚语句：每步操作对应一条回滚SQL

## 异常处理
- ORA-01921: 角色名冲突 -> 检查是否已存在同名角色
- ORA-01937: 角色不存在 -> 确认角色名大小写
- ORA-01938: 不能为角色指定默认角色 -> 使用ALTER USER设置
- ORA-01940: 无法DROP已分配的角色 -> 先REVOKE所有用户分配
