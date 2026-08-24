---
name: "db-kingbase-role-management"
description: "Kingbase角色生命周期管理技能。CREATE ROLE、GRANT/REVOKE、GRANT角色TO用户、SET DEFAULT ROLE、DROP ROLE，全部可逆可回滚。适用场景：角色体系搭建与维护；角色权限调整；角色分配给用户。禁用场景：不授予SUPERUSER/BYPASSRLS等高危属性；不操作用户密码与锁定；变更仅限角色与角色授权，必须可回滚"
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
safe_level: "modify"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 角色生命周期管理

## 核心能力

CREATE ROLE创建角色、对角色GRANT/REVOKE权限、GRANT角色TO用户、SET DEFAULT ROLE激活角色、DROP ROLE删除角色，全部可逆可回滚。

## 适用场景

- 角色体系搭建与维护
- 角色权限调整
- 角色分配给用户
- 默认角色设置

## 禁用场景

- 不授予SUPERUSER/BYPASSRLS等高危属性
- 不操作用户密码与锁定
- 变更仅限角色与角色授权，必须可回滚

## 操作参考

### 1. 创建角色

```sql
-- 创建只读角色
CREATE ROLE ro_role;

-- 创建读写角色
CREATE ROLE rw_role;

-- 创建DDL角色
CREATE ROLE ddl_role;

-- 回滚: DROP ROLE ro_role;
```

### 2. 角色授权

```sql
-- 只读角色授权
GRANT SELECT ON ALL TABLES IN SCHEMA public TO ro_role;
GRANT USAGE ON SCHEMA public TO ro_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO ro_role;

-- 读写角色授权
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO rw_role;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO rw_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO rw_role;

-- DDL角色授权
GRANT CREATE ON SCHEMA public TO ddl_role;
GRANT USAGE ON SCHEMA public TO ddl_role;

-- 回滚:
-- REVOKE SELECT ON ALL TABLES IN SCHEMA public FROM ro_role;
-- REVOKE USAGE ON SCHEMA public FROM ro_role;
```

### 3. 角色分配给用户

```sql
-- 将角色分配给用户
GRANT ro_role TO app_readonly;
GRANT rw_role TO app_readwrite;
GRANT ddl_role TO app_dba;

-- 设置默认角色（登录后自动激活）
SET DEFAULT ROLE ro_role FOR app_readonly;
SET DEFAULT ROLE rw_role FOR app_readwrite;

-- 回滚:
-- REVOKE ro_role FROM app_readonly;
-- RESET DEFAULT ROLE FOR app_readonly;
```

### 4. 修改角色权限

```sql
-- 追加权限
GRANT UPDATE ON ALL TABLES IN SCHEMA public TO ro_role;

-- 回收权限
REVOKE UPDATE ON ALL TABLES IN SCHEMA public FROM ro_role;

-- 修改角色属性
ALTER ROLE rw_role CONNECTION LIMIT 100;
ALTER ROLE rw_role SET statement_timeout = '300s';

-- 回滚: ALTER ROLE rw_role RESET statement_timeout;
```

### 5. 删除角色

```sql
-- 步骤1: 检查角色成员
SELECT r.rolname as role, m.rolname as member
FROM sys_auth_members am
JOIN sys_roles r ON am.roleid = r.oid
JOIN sys_roles m ON am.member = m.oid
WHERE r.rolname = 'rw_role';

-- 步骤2: 回收角色成员
REVOKE rw_role FROM app_readwrite;

-- 步骤3: 回收角色权限
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM rw_role;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM rw_role;
REVOKE USAGE ON SCHEMA public FROM rw_role;

-- 步骤4: 删除角色
DROP ROLE rw_role;

-- 回滚: 按保存的权限快照重建角色并授权
```

## 角色矩阵模板

| 角色 | SELECT | INSERT | UPDATE | DELETE | CREATE | USAGE | CONNECTION LIMIT |
|------|--------|--------|--------|--------|--------|-------|-----------------|
| ro_role | ✓ | - | - | - | - | ✓ | 20 |
| rw_role | ✓ | ✓ | ✓ | ✓ | - | ✓ | 50 |
| ddl_role | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 10 |
