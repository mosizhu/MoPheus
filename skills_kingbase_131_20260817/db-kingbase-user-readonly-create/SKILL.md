---
name: "db-kingbase-user-readonly-create"
description: "Kingbase只读运维账号快速创建技能。核心能力：创建仅具CONNECT与只读(SELECT)权限的运维账号，默认无写权限、无超级权限、无DDL权限。适用场景：监控/只读审计账号开通、第三方只读接入。禁用场景：不赋予superuser、不赋予写或DDL权限、不修改或删除已有账号。"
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
    desc: "新建只读账号名"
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
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 只读运维账号快速创建

> 创建仅具连接与只读查询权限的运维账号，遵循最小权限原则，杜绝超级权限与写权限。变更可回滚（DROP ROLE）。

---

## 一、变更流程

1. 连接目标实例（连接失败则中止并提示）。
2. 创建角色（无超级、无创建角色、登录）：
   ```sql
   CREATE ROLE {username} LOGIN PASSWORD '{password}' NOSUPERUSER NOCREATEDB NOCREATEROLE;
   ```
3. 授予目标库连接与只读权限：
   ```sql
   GRANT CONNECT ON DATABASE {target_db} TO {username};
   GRANT USAGE  ON SCHEMA public TO {username};
   GRANT SELECT ON ALL TABLES IN SCHEMA public TO {username};
   -- 默认 schema 后续新建表也只读（可选）
   ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO {username};
   ```
4. 输出账号信息与回滚语句 `DROP ROLE {username};`

---

## 二、安全边界（出厂红线）

- 绝不赋予 `SUPERUSER` / `CREATEDB` / `CREATEROLE`。
- 绝不授予 `INSERT/UPDATE/DELETE/DDL` 等写权限。
- 不修改、不删除已有账号；密码须满足实例密码策略。
- 变更留痕，回滚语句随结果返回。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-user-readonly-create",
  "username": "u_readonly",
  "target_db": "appdb",
  "privileges": "CONNECT + SELECT(只读)",
  "rollback": "DROP ROLE u_readonly;",
  "safe": true
}
```
