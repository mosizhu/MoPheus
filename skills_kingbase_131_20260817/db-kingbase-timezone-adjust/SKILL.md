---
name: "db-kingbase-timezone-adjust"
description: "Kingbase数据库时区标准化调整技能。核心能力：调整数据库/会话时区参数(timezone)，库级走ALTER DATABASE、会话级走SET，自动记录原值并生成回滚语句。适用场景：时区标准化对齐、业务时区统一。禁用场景：不修改操作系统时区、不修改需重启的核心参数、不批量改写历史数据时间戳。"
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
  - name: "timezone"
    type: "string"
    required: true
    default: ""
    desc: "目标时区（如 Asia/Shanghai / UTC+8）"
  - name: "scope"
    type: "string"
    required: false
    default: "database"
    desc: "调整范围：database(库级) / session(会话级)"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 数据库时区标准化调整

> 调整数据库或会话时区，用于时区标准化对齐。仅改时区参数，不触碰 OS 时区与历史数据。

---

## 一、变更流程

1. 连接目标实例（连接失败则中止并提示）。
2. 记录原时区：`SHOW timezone;`
3. 按 scope 执行：
   ```sql
   -- session
   SET timezone = '{timezone}';
   -- database
   ALTER DATABASE {current_db} SET timezone = '{timezone}';
   ```
4. 输出结果与回滚语句（还原原时区）。

---

## 二、安全边界（出厂红线）

- 不修改操作系统时区。
- 不修改需重启生效的核心参数。
- 不批量改写历史数据时间戳（时区调整仅影响后续时间戳解释）。
- 变更留痕，回滚语句随结果返回。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-timezone-adjust",
  "scope": "database",
  "old_value": "UTC",
  "new_value": "Asia/Shanghai",
  "rollback": "ALTER DATABASE appdb SET timezone = 'UTC';",
  "safe": true
}
```
