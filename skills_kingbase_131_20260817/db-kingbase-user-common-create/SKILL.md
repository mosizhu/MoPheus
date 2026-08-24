---
name: "db-kingbase-user-common-create"
description: "Kingbase普通业务账号轻量化创建技能。核心能力：创建普通业务账号并授予指定库连接与指定schema的常规DML(SELECT/INSERT/UPDATE/DELETE)权限，不含DDL与超级权限。适用场景：新业务接入账号开通、应用服务账号创建。禁用场景：不赋予superuser、不赋予DROP DATABASE等高危权限、不修改或删除已有账号。"
version: "v1.0.0"
tags:
  - "db-modify"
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
  - name: "username"
    type: "string"
    required: true
    default: ""
    desc: "新建业务账号名"
  - name: "password"
    type: "string"
    required: true
    default: ""
    desc: "新账号密码（须满足密码策略复杂度）"
  - name: "target_db"
    type: "string"
    required: true
    default: ""
    desc: "授权访问的数据库名"
  - name: "schema"
    type: "string"
    required: false
    default: "public"
    desc: "授权 schema（默认 public）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 普通业务账号轻量化创建

> 创建普通业务账号，按最小权限授予指定库/schema 的常规 DML 权限，不含 DDL 与超级权限。变更可回滚（DROP ROLE）。

---

## 一、变更流程

1. 连接目标实例（连接失败则中止并提示）。
2. 创建角色：
   ```sql
   CREATE ROLE {username} LOGIN PASSWORD '{password}' NOSUPERUSER NOCREATEDB NOCREATEROLE;
   ```
3. 授予连接与常规 DML 权限：
   ```sql
   GRANT CONNECT ON DATABASE {target_db} TO {username};
   GRANT USAGE  ON SCHEMA {schema} TO {username};
   GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA {schema} TO {username};
   ```
4. 输出账号信息与回滚语句 `DROP ROLE {username};`

---

## 二、安全边界（出厂红线）

- 绝不赋予 `SUPERUSER`、绝不允许 `DROP DATABASE` 等高危操作。
- 不授予 DDL（CREATE/ALTER/DROP 对象）权限。
- 不修改、不删除已有账号；密码须满足实例密码策略。
- 变更留痕，回滚语句随结果返回。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-user-common-create",
  "username": "u_app",
  "target_db": "appdb",
  "schema": "public",
  "privileges": "CONNECT + DML(SELECT/INSERT/UPDATE/DELETE)",
  "rollback": "DROP ROLE u_app;",
  "safe": true
}
```
