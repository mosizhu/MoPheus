---
name: "db-kingbase-connection-limit-modify"
description: "Kingbase普通连接数限制微调技能。核心能力：调整角色级连接限制(ALTER ROLE ... CONNECTION LIMIT n)或运行时调整非核心连接参数，自动记录原值并生成回滚语句。适用场景：单账号连接数限制、防止连接风暴、多租户连接配额。禁用场景：不修改全局max_connections(需重启)、不修改sys_hba.conf、不终止已有连接。"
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
    desc: "目标角色名"
  - name: "connection_limit"
    type: "integer"
    required: true
    default: -1
    desc: "连接数上限（-1 表示不限制）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 普通连接数限制微调

> 调整角色级连接数上限，用于限流与多租户配额，自动记录原值并生成回滚语句。不触碰全局 max_connections 与 sys_hba.conf。

---

## 一、变更流程

1. 连接目标实例（连接失败则中止并提示）。
2. 记录原限制：`SELECT rolconnlimit FROM sys_roles WHERE rolname = '{username}';`
3. 执行调整：
   ```sql
   ALTER ROLE {username} CONNECTION LIMIT {connection_limit};
   ```
4. 输出结果与回滚语句 `ALTER ROLE {username} CONNECTION LIMIT {原值};`

---

## 二、安全边界（出厂红线）

- 不修改全局 `max_connections`（需重启，不在本技能范围）。
- 不修改 `sys_hba.conf`、不调整认证规则。
- 不终止已有连接（仅限制后续新连接）。
- 变更留痕，回滚语句随结果返回。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-connection-limit-modify",
  "username": "u_app",
  "old_limit": -1,
  "new_limit": 50,
  "rollback": "ALTER ROLE u_app CONNECTION LIMIT -1;",
  "safe": true
}
```
