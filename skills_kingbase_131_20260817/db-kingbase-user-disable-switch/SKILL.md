---
name: "db-kingbase-user-disable-switch"
description: "Kingbase闲置账号启用/禁用切换技能。核心能力：对普通闲置账号执行NOLOGIN/LOGIN切换(ALTER ROLE ... NOLOGIN|LOGIN)，不删除账号。适用场景：离职/闲置账号禁用、临时启用账号。禁用场景：不删除账号、不修改密码、不处理超级管理员账号。"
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
    desc: "目标账号名"
  - name: "action"
    type: "string"
    required: true
    default: "disable"
    desc: "操作：disable(置NOLOGIN) / enable(置LOGIN)"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 闲置账号启用/禁用切换

> 对普通账号做登录态切换（NOLOGIN/LOGIN），仅禁用登录能力、不删除账号、不破坏权限。变更可回滚（反向 ALTER ROLE）。

---

## 一、变更流程

1. 连接目标实例（连接失败则中止并提示）。
2. 校验目标账号非超级用户（超级账号切换须走变更工单）：
   ```sql
   SELECT rolname, rolsuper, rolcanlogin FROM sys_roles WHERE rolname = '{username}';
   ```
3. 按 action 执行：
   ```sql
   -- disable
   ALTER ROLE {username} NOLOGIN;
   -- enable
   ALTER ROLE {username} LOGIN;
   ```
4. 输出结果与回滚语句（反向 `ALTER ROLE {username} LOGIN|NOLOGIN;`）。

---

## 二、安全边界（出厂红线）

- 不删除账号、不修改密码、不改动权限。
- 不处理超级管理员账号（须走变更工单）。
- 已建立的活跃会话不受影响，仅阻止后续新登录。
- 变更留痕，回滚语句随结果返回。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-user-disable-switch",
  "username": "u_idle",
  "action": "disable",
  "result": "NOLOGIN set",
  "rollback": "ALTER ROLE u_idle LOGIN;",
  "safe": true
}
```
