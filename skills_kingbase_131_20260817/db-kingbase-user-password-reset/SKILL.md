---
name: "db-kingbase-user-password-reset"
description: "Kingbase普通账号密码合规重置技能。核心能力：按实例密码策略合规重置普通账号密码(ALTER ROLE ... PASSWORD)，校验密码复杂度与过期策略。适用场景：普通账号密码过期重置、普通账号密码遗忘重置。禁用场景：不重置超级管理员账号(须走变更工单)、不修改账号权限、不锁定或解锁账号。"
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
    desc: "待重置密码的普通账号名"
  - name: "new_password"
    type: "string"
    required: true
    default: ""
    desc: "新密码（须满足密码策略复杂度）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 普通账号密码合规重置

> 对普通账号执行合规的密码重置，强制校验密码复杂度，记录操作留痕。超级管理员重置不在本技能范围。

---

## 一、变更流程

1. 连接目标实例（连接失败则中止并提示）。
2. 校验目标账号非超级用户：
   ```sql
   SELECT rolname, rolsuper FROM sys_roles WHERE rolname = '{username}';
   ```
   若 `rolsuper = true` → 拒绝执行并提示“超级管理员密码重置须走变更工单”。
3. 校验新密码复杂度（长度/大小写/数字/特殊字符，参照实例 password_check 策略），不合规则拒绝。
4. 执行重置：
   ```sql
   ALTER ROLE {username} PASSWORD '{new_password}';
   ```
5. 输出结果；提示原密码不可逆，须由安全流程妥善保管交接记录。

---

## 二、安全边界（出厂红线）

- 禁止重置超级管理员（`rolsuper = true`）账号。
- 不修改账号权限、不锁定/解锁账号。
- 新密码须通过实例密码策略校验，禁止明文弱口令。
- 操作全程留痕，记录操作人/时间/账号（不记录明文密码）。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-user-password-reset",
  "username": "u_app",
  "result": "password reset ok",
  "complexity_check": "passed",
  "safe": true
}
```
