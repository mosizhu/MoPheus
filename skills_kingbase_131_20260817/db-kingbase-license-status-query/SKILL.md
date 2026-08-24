---
name: "db-kingbase-license-status-query"
description: "Kingbase授权(license)状态查询技能。核心能力：查询授权文件路径、授权概览、有效期与剩余天数、授权容量上限、授权有效性校验。适用场景：授权到期预警、实例无法启动或连接数受限排查、集群授权容量核对。禁用场景：不修改授权文件、不替换授权、不重启实例。"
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
  - name: "license_path"
    type: "string"
    required: false
    default: ""
    desc: "授权文件显式路径（可选，默认读取 license_path 参数）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# db-kingbase-license-status-query

## 一、推理框架

```text
[用户请求]
    |
    +-- 查询授权文件位置? --> 执行 SHOW license_path
    +-- 查询授权概览? --> 执行 SELECT * FROM sys_license / sys_show_license()
    +-- 查询剩余有效期? --> 派生 expire_date - current_date
    +-- 校验授权是否有效? --> 执行 sys_is_license_valid()
    +-- 核对授权容量? --> 比对 max_instances/max_cpu 与当前规模
    +-- 替换/更新授权? --> 超出范围，仅输出指引
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- Kingbase 为商用数据库，授权(license)控制实例能否启动、可连接数、可用 CPU 核数、是否启用集群等企业特性
- 授权到期或超容量会导致实例启动失败、连接被拒绝、集群功能不可用，属高优先级排查项
- 本技能仅做查询与预警，不修改、不替换授权文件，不重启实例；授权变更须由 DBA 走变更流程

## 二、查询/操作SQL章节

### 2.1 授权文件路径与参数

```sql
-- 查询授权文件配置路径（kingbase.conf 中 license_path）
SHOW license_path;

-- 查询与授权相关的全部参数
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE '%license%'
ORDER BY name;
```

### 2.2 授权概览查询

```sql
-- 方式一：系统视图（V8R6 / V9 均支持，列名随版本略有差异）
SELECT * FROM sys_license;

-- 方式二：文本形式（兼容性最好，返回授权完整信息文本）
SELECT sys_show_license();

-- 方式三：仅校验当前授权是否有效（返回 t/f）
SELECT sys_is_license_valid() AS license_valid;
```

### 2.3 授权有效期与剩余天数

```sql
-- 派生剩余天数（列名随版本可能不同，常见为 expire_date；
--   若 sys_license 无 expire_date 列，请改用 sys_show_license() 文本解析）
SELECT lic_name,
       lic_id,
       lic_type,
       product_name,
       customer_name,
       issue_date,
       expire_date,
       (expire_date - current_date) AS remaining_days,
       max_instances,
       max_cpu
FROM sys_license;

-- 到期预警：剩余天数不足 30 天
SELECT lic_name, expire_date, (expire_date - current_date) AS remaining_days
FROM sys_license
WHERE (expire_date - current_date) < 30;
```

### 2.4 授权容量与实际规模核对

```sql
-- 查询当前数据库数量（与授权 max_instances 比对）
SELECT count(*) AS current_db_count
FROM sys_database
WHERE datallowconn = true;

-- 查询当前允许的最大连接（与授权容量、业务需求比对）
SELECT name, setting
FROM sys_settings
WHERE name IN ('max_connections', 'superuser_reserved_connections');

-- 查询当前 CPU 核数（与授权 max_cpu 比对）
SELECT count(*) AS cpu_cores
FROM sys_cpu();
```

## 三、版本兼容性说明（V8R6 vs V9）

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_license 视图 | 支持 | 支持 | 列名/字段略有差异 |
| sys_show_license() | 支持 | 支持 | 文本输出，兼容性最佳 |
| sys_is_license_valid() | 部分版本 | 支持 | 用于快速有效性校验 |
| license_path 参数 | 支持 | 支持 | 指定授权文件位置 |

**适配策略**：
- 优先使用 `SELECT sys_show_license();` 获取完整授权文本，兼容性最强
- 结构化字段（expire_date / max_instances / max_cpu）随版本不同，查询前先 `SELECT * FROM sys_license;` 确认列名
- 集群(RAC / 读写分离 / 多实例)场景下，授权通常按实例数或 CPU 核数计量，需逐一核对各节点

## 四、能力边界与关联技能定位

### 本技能定位
Kingbase 授权状态专项查询技能。负责授权文件路径、概览、有效期、容量上限与有效性的只读诊断，用于到期预警与启动/连接受限的根因定位。

### 与关联技能的边界划分
- 与 version-check：version-check 关注版本与补丁级别，本技能关注授权有效性，二者互补
- 与 basic-check：basic-check 巡检发现实例异常时，若怀疑授权问题可引导调用本技能
- 授权替换/更新属变更操作，超出本技能范围，须由 DBA 按变更流程（备份原授权、低峰期替换、重启验证）执行

## 五、推理总结

本技能聚焦 Kingbase 授权(license)状态查询。核心覆盖维度：
- 授权文件路径：license_path 参数
- 授权概览：sys_license 视图 / sys_show_license() 文本
- 有效期：expire_date 派生 remaining_days，提供到期预警
- 容量上限：max_instances / max_cpu 与实际规模核对
- 有效性：sys_is_license_valid() 快速校验

本技能严格为"查询"定位能力：
- 不修改授权文件、不替换授权、不重启实例
- 授权变更由 DBA 在变更窗口执行，本技能仅提供诊断信息与到期预警
