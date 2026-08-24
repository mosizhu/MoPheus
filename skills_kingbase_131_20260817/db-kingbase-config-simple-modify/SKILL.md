---
name: "db-kingbase-config-simple-modify"
description: "Kingbase常规非核心配置轻量修改技能。核心能力：对运行时可改(context=user/db/sighup)的非核心参数执行ALTER SYSTEM SET或SET轻量修改，自动记录原值与回滚语句。适用场景：会话级/库级轻量参数调整、日志阈值微调、临时性能参数变更。禁用场景：不修改需重启生效的核心参数(shared_buffers/max_connections等)、不修改认证与安全配置(sys_hba.conf/密码策略)、不直接编辑kingbase.conf文件。"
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
  - name: "param_name"
    type: "string"
    required: true
    default: ""
    desc: "目标参数名（须为运行态可改非核心参数）"
  - name: "param_value"
    type: "string"
    required: true
    default: ""
    desc: "目标参数值"
  - name: "scope"
    type: "string"
    required: false
    default: "db"
    desc: "修改范围：user(会话)/db(库级，需ALTER DATABASE)/system(全局ALTER SYSTEM)"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 常规非核心配置轻量修改

> 对运行态可改的非核心参数做轻量、可回滚的参数调整。所有变更前自动采集原值并生成回滚语句，全程留痕，不触碰需重启的核心参数与安全配置。

---

## 一、变更流程

1. 连接目标实例（连接失败则中止并提示，不抛出原始异常栈）。
2. 校验目标参数：`SELECT context, setting, pending_restart FROM sys_settings WHERE name = $param_name;`
   - 若 `context IN ('postmaster','internal')` → 拒绝执行并提示“该参数需重启生效，不在本技能范围”。
   - 若参数属安全/认证类（sys_hba、password_encryption、ssl 等）→ 拒绝执行。
3. 记录原值，按 scope 执行：
   - `user`：`SET {param_name} = '{param_value}';`
   - `db`：`ALTER DATABASE {current_db} SET {param_name} = '{param_value}';`
   - `system`：`ALTER SYSTEM SET {param_name} = '{param_value}';`（必要时提示 `sys_reload_conf()`）
4. 输出：变更结果 + 回滚语句 `ALTER SYSTEM SET {param_name} = '{原值}';`

---

## 二、安全边界（出厂红线）

- 禁止修改需重启的核心参数（shared_buffers、max_connections、listen_addresses 等）。
- 禁止修改认证/安全配置（sys_hba.conf、password_encryption、SSL 相关）。
- 禁止直接写 `kingbase.conf` 文件，统一走 `ALTER SYSTEM`/`SET`。
- 所有变更必须返回回滚语句并建议记录到变更工单，可追溯、可回滚。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-config-simple-modify",
  "param": "work_mem",
  "old_value": "4MB",
  "new_value": "16MB",
  "scope": "db",
  "rollback": "ALTER DATABASE appdb SET work_mem = '4MB';",
  "safe": true
}
```
