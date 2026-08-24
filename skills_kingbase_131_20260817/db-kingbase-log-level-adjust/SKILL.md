---
name: "db-kingbase-log-level-adjust"
description: "Kingbase日志级别动态微调技能。核心能力：运行时动态调整日志相关参数(log_min_messages/log_min_duration_statement/log_statement等)并自动记录原值、生成回滚语句。适用场景：临时提升日志详细度排查问题、慢查询阈值临时调整。禁用场景：不修改日志文件路径、不清理日志文件、不修改非日志类参数。"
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
    desc: "日志参数名（log_min_messages / log_min_duration_statement / log_statement 等）"
  - name: "param_value"
    type: "string"
    required: true
    default: ""
    desc: "目标参数值"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 日志级别动态微调

> 运行时动态调整日志采集参数，用于临时排查，自动记录原值并生成回滚语句，不触碰日志文件路径与文件清理。

---

## 一、变更流程

1. 连接目标实例（连接失败则中止并提示）。
2. 校验参数属于日志类（`log_*`）且改动非文件级：
   ```sql
   SELECT name, setting, context FROM sys_settings WHERE name = '{param_name}';
   ```
   若非 `log_*` 前缀 → 拒绝执行。
3. 记录原值，执行：
   ```sql
   ALTER SYSTEM SET {param_name} = '{param_value}';
   SELECT sys_reload_conf();
   ```
4. 输出结果与回滚语句 `ALTER SYSTEM SET {param_name} = '{原值}';`。

---

## 二、安全边界（出厂红线）

- 不修改日志文件路径（`log_directory`/`log_destination` 等文件级配置谨慎处理，仅允许运行态可改项）。
- 不清理、不删除日志文件。
- 不修改非日志类参数。
- 变更留痕，回滚语句随结果返回，建议排查后及时还原。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-log-level-adjust",
  "param": "log_min_duration_statement",
  "old_value": "-1",
  "new_value": "1000",
  "rollback": "ALTER SYSTEM SET log_min_duration_statement = '-1';",
  "safe": true
}
```
