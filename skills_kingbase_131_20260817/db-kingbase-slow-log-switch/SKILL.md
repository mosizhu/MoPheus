---
name: "db-kingbase-slow-log-switch"
description: "Kingbase慢查询日志开关控制技能。核心能力：开启/关闭慢查询日志采集(调整log_min_duration_statement/log_statement等运行时参数)，自动记录原值并生成回滚语句。适用场景：临时开启慢查询采集排查性能问题、排查后关闭。禁用场景：不修改日志文件路径、不清理日志文件、不修改非日志类参数。"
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
  - name: "action"
    type: "string"
    required: true
    default: "on"
    desc: "操作：on(开启) / off(关闭)"
  - name: "threshold_ms"
    type: "integer"
    required: false
    default: 1000
    desc: "开启时的慢查询阈值(毫秒，默认1000)"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 慢查询日志开关控制

> 运行时开启/关闭慢查询日志采集，用于临时性能排查，自动记录原值并生成回滚语句，不触碰日志文件路径与文件清理。

---

## 一、变更流程

1. 连接目标实例（连接失败则中止并提示）。
2. 记录原值：`SHOW log_min_duration_statement;`
3. 按 action 执行：
   ```sql
   -- on
   ALTER SYSTEM SET log_min_duration_statement = '{threshold_ms}';
   -- off
   ALTER SYSTEM SET log_min_duration_statement = '-1';
   SELECT sys_reload_conf();
   ```
4. 输出结果与回滚语句（还原原 `log_min_duration_statement`）。

---

## 二、安全边界（出厂红线）

- 不修改日志文件路径（`log_directory` 等）。
- 不清理、不删除日志文件。
- 不修改非日志类参数。
- 变更留痕，回滚语句随结果返回，建议排查后及时关闭以降 IO 开销。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-slow-log-switch",
  "action": "on",
  "threshold_ms": 1000,
  "old_value": "-1",
  "rollback": "ALTER SYSTEM SET log_min_duration_statement = '-1';",
  "safe": true
}
```
