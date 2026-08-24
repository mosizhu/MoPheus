---
name: "db-kingbase-version-check"
description: "Kingbase版本信息校验技能。核心能力：查询Kingbase版本号、兼容模式(Oracle/PG)、编译信息与补丁级别、企业版/标准版标识、小版本核对。适用场景：版本确认、升级前版本核对、兼容模式确认、补丁级别核验。禁用场景：不执行版本升级、不修改任何配置参数、不启停实例。"
version: "v1.0.0"
tags:
  - "db-query"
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
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 版本信息校验

> 以只读方式查询 Kingbase 实例的版本与兼容模式信息，用于版本确认、升级前核对与补丁核验。本技能不修改任何数据或配置。

---

## 一、查询逻辑

1. 连接目标实例（连接失败则记录并跳过，不抛出原始异常栈）。
2. 通过如下 SQL 采集版本信息：

```sql
-- 版本号与兼容模式
SELECT version();
SHOW kingbase_compatible;          -- Oracle / PG 兼容模式
-- 企业版/标准版与补丁级别
SELECT name, setting FROM sys_settings
 WHERE name IN ('kingbase_version','server_version','server_version_num');
-- 编译信息（可选）
SELECT name, setting FROM sys_settings WHERE name = 'configure_options';
```

3. 结构化输出版本号、兼容模式、版本数值、企业版/标准版标识。

---

## 二、安全边界

- 仅执行只读查询，不执行 `ALTER SYSTEM`、不修改 `kingbase.conf`。
- 不执行版本升级、补丁安装、实例启停。
- 不收集业务数据，仅读取实例元数据。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-version-check",
  "instance": "192.168.1.10:54321",
  "version": "V009R001C001B0024",
  "compatible_mode": "Oracle",
  "server_version_num": 120000,
  "edition": "企业版",
  "safe": true
}
```
