---
name: "db-kingbase-extension-manage"
description: "Kingbase扩展插件管理技能。核心能力：扩展安装/卸载/升级、扩展依赖检查、扩展版本管理、扩展使用情况查询。适用场景：扩展插件全生命周期管理、扩展兼容性检查、扩展升级评估。禁用场景：不卸载已被其他对象依赖的扩展。"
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
  - name: "extension_name"
    type: "string"
    required: false
    default: ""
    desc: "扩展名（可选）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 扩展插件管理技能

> 负责Kingbase数据库扩展（extension）的全生命周期管理。包括安装、卸载、升级、依赖检查和版本管理。

---

## 〇、Kingbase配置文件命名说明

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

> 部分扩展需要先在`kingbase.conf`中设置`shared_preload_libraries`才能加载。

---

## 一、推理框架：扩展管理决策链

```
扩展管理需求
    |
    v
[步骤1] 确认当前状态
    | 已安装 / 可用 / 不存在
    v
[步骤2] 评估依赖
    | shared_preload_libraries / schema
    v
[步骤3] 执行安装/升级/卸载
    v
[步骤4] 验证生效
```

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 扩展已安装 | sys_extension | 记录当前状态 |
| 扩展依赖 | sys_depend | 检查依赖对象 |
| shared_preload_libraries | SHOW shared_preload_libraries; | 包含所需库 |
| 当前用户权限 | current_user | 需SUPERUSER |

### 2.2 扩展查询

```sql
-- 已安装扩展
SELECT extname, extversion, extnamespace::regnamespace
FROM sys_extension
ORDER BY extname;

-- 可用扩展
SELECT name, default_version, installed_version, comment
FROM sys_available_extensions
ORDER BY name;

-- 扩展版本
SELECT name, default_version, installed_version,
       CASE
         WHEN installed_version IS NULL THEN '未安装'
         WHEN default_version = installed_version THEN '已是最新'
         ELSE '可升级'
       END AS status
FROM sys_available_extensions
ORDER BY name;
```

### 2.3 扩展安装

#### 2.3.1 普通扩展安装

```sql
-- 安装扩展
CREATE EXTENSION IF NOT EXISTS sys_stat_statements;
CREATE EXTENSION IF NOT EXISTS sys_trgm;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS btree_gin;
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- 指定版本
-- CREATE EXTENSION pg_trgm VERSION '1.4';

-- 指定schema
-- CREATE EXTENSION sys_trgm SCHEMA extensions;
```

#### 2.3.2 需预加载的扩展

```sql
-- 查看当前shared_preload_libraries
SHOW shared_preload_libraries;

-- 添加扩展（需重启）
-- ALTER SYSTEM SET shared_preload_libraries = 'sys_stat_statements,sys_trgm,sys_audit';
-- 需重启实例

-- 重启后执行
-- CREATE EXTENSION sys_audit;
```

### 2.4 扩展升级

```sql
-- 查询可升级的扩展
SELECT name, default_version, installed_version
FROM sys_available_extensions
WHERE installed_version IS NOT NULL
  AND default_version != installed_version
ORDER BY name;

-- 升级单个扩展
-- ALTER EXTENSION pg_trgm UPDATE;

-- 升级所有可升级扩展
-- 需逐个执行，Kingbase没有ALL EXTENSIONS语法
```

### 2.5 扩展卸载

```sql
-- 卸载扩展（不影响依赖对象则直接执行）
-- DROP EXTENSION IF EXISTS pg_trgm;

-- 强制级联删除（删除依赖对象）
-- DROP EXTENSION IF EXISTS pg_trgm CASCADE;
```

### 2.6 变更后验证

```sql
-- 验证扩展已加载
SELECT extname, extversion FROM sys_extension
WHERE extname = '<extension_name>';

-- 验证扩展功能
-- 例如 sys_stat_statements
SELECT count(*) FROM sys_stat_statements;
```

---

## 三、查询/操作SQL章节

### 3.1 扩展依赖分析

```sql
-- 扩展依赖的对象
SELECT e.extname,
       d.refobjid::regclass AS dependent_object,
       d.deptype
FROM sys_extension e
LEFT JOIN sys_depend d ON d.objid = e.oid
WHERE e.extname = '<extension_name>';
```

### 3.2 扩展使用情况

```sql
-- 哪些schema使用特定扩展的对象
SELECT n.nspname, count(*) AS obj_count
FROM sys_namespace n
JOIN sys_class c ON c.relnamespace = n.oid
WHERE c.reltype::regtype::text LIKE '%<extension_name>%'
GROUP BY n.nspname;
```

### 3.3 扩展版本兼容性

```sql
-- 已安装扩展版本与当前Kingbase版本兼容性检查
SELECT e.extname, e.extversion,
       (SELECT substring(version(), 'V[0-9]+')) AS kb_version
FROM sys_extension e
ORDER BY e.extname;
```

### 3.4 预加载库检查

```sql
-- 当前预加载的库
SHOW shared_preload_libraries;

-- 各预加载库的统计
SELECT name, setting, unit
FROM sys_settings
WHERE name = 'shared_preload_libraries';
```

---

## 四、常用扩展说明

| 扩展名 | 功能 | 是否需预加载 |
|-------|------|------------|
| sys_stat_statements | SQL统计 | 是 |
| sys_trgm | 文本相似度搜索 | 否 |
| pgcrypto | 加密函数 | 否 |
| btree_gin | GIN支持B树 | 否 |
| btree_gist | GiST支持B树 | 否 |
| tablefunc | 交叉表函数 | 否 |
| uuid-ossp | UUID生成 | 否 |
| sys_audit | 审计日志 | 是 |
| sys_hint_plan | 查询计划提示 | 是 |
| sys_snapshots | 快照管理 | 否 |

---

## 五、版本兼容性说明

| 项目 | V8R6 | V9 | 说明 |
|-----|-----|----|------|
| CREATE EXTENSION | 支持 | 支持 | 兼容 |
| ALTER EXTENSION UPDATE | 支持 | 支持 | 兼容 |
| sys_available_extensions | 支持 | 增强 | V9更多扩展 |
| shared_preload_libraries | 支持 | 增强 | V9更多库 |
| 扩展版本管理 | 基础 | 增强 | V9更细粒度 |

---

## 六、推理总结

本技能聚焦Kingbase扩展插件管理。核心能力：

1. **扩展查询**：已安装/可用/版本状态
2. **扩展安装**：普通安装、预加载安装
3. **扩展升级**：版本升级
4. **扩展卸载**：依赖检查后卸载
5. **依赖管理**：预加载库配置

**变更能力边界**：
- ✅ 可执行：CREATE/DROP/ALTER EXTENSION
- ⚠️ 提供方案：预加载库修改需重启
- ❌ 不执行：强制删除被依赖的扩展

> **适用场景**: 扩展安装/升级/卸载、依赖检查、版本管理
