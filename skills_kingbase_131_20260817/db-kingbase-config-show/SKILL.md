---
name: "db-kingbase-config-show"
description: "Kingbase默认配置查看技能。核心能力：查询kingbase.conf当前参数值、默认值、参数可修改上下文(context)、参数来源(source)、待重启生效项清单。适用场景：参数核对、配置基线比对、运行态与文件态差异检查。禁用场景：不修改任何参数、不修改kingbase.conf、不执行实例重启。"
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
  - name: "param_filter"
    type: "string"
    required: false
    default: ""
    desc: "参数名模糊匹配（可选，如 shared_buffers / max_connections）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 默认配置查看

> 以只读方式查看 Kingbase 运行参数当前值、默认值与可修改上下文，用于配置核对与基线比对。本技能不修改任何配置。

---

## 一、查询逻辑

1. 连接目标实例（连接失败则记录并跳过，不抛出原始异常栈）。
2. 通过如下 SQL 采集参数信息：

```sql
-- 当前值 / 默认值 / 可修改上下文 / 来源
SELECT name,
       setting      AS current_value,
       boot_val     AS default_value,
       context,
       source,
       pending_restart
FROM sys_settings
WHERE ($1 = '' OR name ILIKE '%' || $1 || '%')
ORDER BY name;
```

3. 标记 `pending_restart = true` 的参数（已改文件但需重启生效）与 `context = 'postmaster'` 的参数（仅重启可改）。

---

## 二、安全边界

- 仅查询 `sys_settings`，不执行 `ALTER SYSTEM`、不修改 `kingbase.conf`。
- 不重启实例、不修改任何运行参数。
- 不展示口令等敏感参数明文（`password_encryption` 等仅显示算法名）。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-config-show",
  "instance": "192.168.1.10:54321",
  "params": [
    {"name": "shared_buffers", "current": "8GB", "default": "128MB", "context": "postmaster", "pending_restart": false},
    {"name": "max_connections", "current": "500", "default": "100", "context": "postmaster", "pending_restart": false}
  ],
  "safe": true
}
```
