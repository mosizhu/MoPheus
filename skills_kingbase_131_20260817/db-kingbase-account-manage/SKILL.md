---
name: "db-kingbase-account-manage"
description: "Kingbase账号生命周期管理技能。创建账号、合规密码重置、账号锁定/解锁、账号回收，全部可逆可回滚。适用场景：新业务账号开通；密码合规轮换；闲置/风险账号锁定。禁用场景：不赋予SUPERUSER/BYPASSRLS等高危权限；不处理超级管理员账号（须走变更工单）；回收(DROP ROLE)前必须二次确认并保存权限快照"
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

# Kingbase 账号生命周期管理

## 核心能力

创建账号、合规密码重置、账号锁定/禁用与启用、账号回收（DROP ROLE），全部可逆可回滚，支持保存权限快照以便重建。

## 适用场景

- 新业务账号开通
- 密码合规轮换
- 闲置/风险账号锁定
- 离职账号回收

## 禁用场景

- 不赋予SUPERUSER/BYPASSRLS等高危权限
- 不处理超级管理员账号（须走变更工单）
- 回收(DROP ROLE)前必须二次确认并保存权限快照

## 操作参考

### 1. 创建业务账号

```sql
-- 创建账号
CREATE USER app_user WITH PASSWORD '<secure_password>';

-- 授权（按需）
GRANT CONNECT ON DATABASE mydb TO app_user;
GRANT USAGE ON SCHEMA public TO app_user;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO app_user;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO app_user;

-- 设置默认权限（未来新建表自动授权）
ALTER DEFAULT PRIVILEGES IN SCHEMA public
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app_user;

-- 设置连接限制
ALTER ROLE app_user CONNECTION LIMIT 50;

-- 回滚: DROP USER app_user;
```

### 2. 密码重置

```sql
-- 查看密码策略
SELECT * FROM sys_roles WHERE rolname = 'app_user';

-- 合规重置密码
ALTER USER app_user WITH PASSWORD '<new_password>';

-- 设置密码过期（强制下次登录修改）
ALTER USER app_user VALID UNTIL 'now';

-- 回滚: ALTER USER app_user WITH PASSWORD '<old_password>';
```

### 3. 账号锁定/禁用

```sql
-- 方式1: 禁用登录权限
ALTER ROLE app_user NOLOGIN;

-- 回滚: ALTER ROLE app_user LOGIN;

-- 方式2: 设置过期时间
ALTER ROLE app_user VALID UNTIL '2026-08-15';

-- 回滚: ALTER ROLE app_user VALID UNTIL 'infinity';
```

### 4. 账号回收

```sql
-- 步骤1: 保存权限快照
SELECT rolname, rolsuper, rolcreaterole, rolcreatedb, rolcanlogin,
       rolconnlimit, rolvaliduntil
FROM sys_roles WHERE rolname = 'app_user';

SELECT table_schema, table_name, privilege_type
FROM information_schema.table_privileges
WHERE grantee = 'app_user';

-- 步骤2: 回收权限
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM app_user;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM app_user;
REVOKE USAGE ON SCHEMA public FROM app_user;
REVOKE CONNECT ON DATABASE mydb FROM app_user;

-- 步骤3: 删除账号
DROP ROLE app_user;

-- 回滚: 按保存的权限快照重建账号并授权
```

## 安全检查清单

| 检查项 | 要求 |
|--------|------|
| 密码长度 | >= 12位 |
| 密码复杂度 | 大小写+数字+特殊字符 |
| 连接限制 | 设置CONNECTION LIMIT |
| 权限范围 | 最小权限原则 |
| 来源限制 | sys_hba.conf限制IP |
| 审计 | 记录创建/删除操作 |
