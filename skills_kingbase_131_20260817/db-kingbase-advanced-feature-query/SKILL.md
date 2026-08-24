---
name: "db-kingbase-advanced-feature-query"
description: "Kingbase高级特性查询技能。核心能力：窗口函数用法查询、CTE递归查询示例、JSON/JSONB操作参考、分区表管理查询、角色管理查询、扩展插件查询。适用场景：查询Kingbase高级特性用法、检查特性版本兼容性、获取高级SQL写法参考。禁用场景：不执行实际DDL创建、不修改角色权限、不执行版本升级。"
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
  - name: "feature_type"
    type: "string"
    required: false
    default: ""
    desc: "特性类型：window/cte/json/partition/role（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 高级特性查询

> 负责Kingbase高级特性的查询与参考：窗口函数、CTE递归、JSON/JSONB操作、分区表管理、角色管理、扩展插件。本技能仅提供查询与用法参考，不创建角色、不授权、不安装扩展、不执行任何DDL/DCL。

---

## 一、推理框架：高级特性查询链

```
用户需要高级特性用法/兼容性检查
    |
    v
[步骤1] 按feature_type分类查询
    | window → 窗口函数用法与示例
    | cte → CTE递归查询示例
    | json → JSON/JSONB操作参考
    | partition → 分区表管理查询
    | role → 角色管理查询
    v
[步骤2] 版本兼容性确认
    | 检查当前Kingbase版本是否支持该特性
    v
[步骤3] 输出用法参考与示例（不自动执行DDL）
```

---

## 二、标准化查询能力（仅查询参考，不执行变更）

> 本技能所有操作均为只读查询与用法参考，不创建角色、不授权、不安装扩展、不执行任何DDL/DCL。

### 二.1 角色管理查询

```sql
-- 查看所有角色及其属性（仅查询，不创建、不授权）
SELECT rolname, rolsuper, rolcreatedb, rolcreaterole, rolinherit, rolcanlogin, rolreplication
FROM sys_roles
WHERE rolname NOT LIKE 'sys_%'
ORDER BY rolname;

-- 查看角色成员关系
SELECT r.rolname AS role,
       m.rolname AS member,
       am.admin_option
FROM sys_auth_members am
JOIN sys_roles r ON am.roleid = r.oid
JOIN sys_roles m ON am.member = m.oid
ORDER BY r.rolname, m.rolname;
```

### 二.2 扩展插件查询与可用性评估

```sql
-- 查看可用扩展
SELECT name, default_version, installed_version, comment
FROM sys_available_extensions
ORDER BY name;

-- 查看已安装扩展
SELECT extname, extversion
FROM sys_extension
ORDER BY extname;

-- 扩展安装评估（仅提供命令，不自动执行；实际安装须由DBA在独立变更流程中执行）
-- CREATE EXTENSION IF NOT EXISTS sys_stat_statements;
-- CREATE EXTENSION IF NOT EXISTS sys_trgm;
-- CREATE EXTENSION IF NOT EXISTS pgcrypto;
```

---

## 三、窗口函数查询参考

```sql
-- ROW_NUMBER: 为每组数据分配唯一序号
SELECT id, category, value,
       ROW_NUMBER() OVER (PARTITION BY category ORDER BY value DESC) AS rn
FROM sample_table;

-- RANK: 排名（相同值排名相同，后续跳跃）
SELECT id, score,
       RANK() OVER (ORDER BY score DESC) AS rank
FROM students;

-- DENSE_RANK: 密集排名（相同值排名相同，后续连续）
SELECT id, score,
       DENSE_RANK() OVER (ORDER BY score DESC) AS dense_rank
FROM students;

-- LAG/LEAD: 前后行取值
SELECT id, date, amount,
       LAG(amount, 1) OVER (ORDER BY date) AS prev_amount,
       LEAD(amount, 1) OVER (ORDER BY date) AS next_amount
FROM sales;

-- SUM/AVG OVER: 累计计算
SELECT id, date, amount,
       SUM(amount) OVER (ORDER BY date ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cum_sum
FROM sales;
```

---

## 四、CTE递归查询

```sql
-- 递归CTE查询树形结构
WITH RECURSIVE tree AS (
    -- 锚定成员：根节点
    SELECT id, name, parent_id, 0 AS level
    FROM org_structure
    WHERE parent_id IS NULL

    UNION ALL

    -- 递归成员：子节点
    SELECT o.id, o.name, o.parent_id, tree.level + 1
    FROM org_structure o
    JOIN tree ON o.parent_id = tree.id
)
SELECT * FROM tree ORDER BY level, id;

-- 递归路径查询
WITH RECURSIVE path_cte AS (
    SELECT id, name, parent_id, name AS path
    FROM categories
    WHERE parent_id IS NULL

    UNION ALL

    SELECT c.id, c.name, c.parent_id, path_cte.path || ' > ' || c.name
    FROM categories c
    JOIN path_cte ON c.parent_id = path_cte.id
)
SELECT * FROM path_cte ORDER BY path;
```

---

## 五、JSON/JSONB操作参考

```sql
-- 创建JSONB列
ALTER TABLE products ADD COLUMN attrs JSONB;

-- JSONB查询
SELECT * FROM products WHERE attrs @> '{"color": "red"}';

-- JSONB路径查询
SELECT attrs ->> 'name' AS product_name,
       attrs -> 'price' AS price
FROM products;

-- JSONB聚合
SELECT category,
       jsonb_agg(jsonb_build_object('id', id, 'name', attrs ->> 'name')) AS items
FROM products
GROUP BY category;

-- JSONB更新
UPDATE products
SET attrs = attrs || '{"updated": true}'::jsonb
WHERE id = 1;

-- JSONB索引（GIN索引）
CREATE INDEX idx_products_attrs ON products USING GIN (attrs);
```

---

## 六、分区表管理查询

```sql
-- 查看所有分区表
SELECT parent.relname AS parent_table,
       child.relname AS partition_name,
       sys_get_expr(child.relpartbound, child.oid) AS partition_bound,
       sys_size_pretty(sys_total_relation_size(child.oid)) AS size
FROM sys_inherits
JOIN sys_class parent ON sys_inherits.inhparent = parent.oid
JOIN sys_class child ON sys_inherits.inhrelid = child.oid
WHERE parent.relnamespace = (SELECT oid FROM sys_namespace WHERE nspname = 'public')
ORDER BY parent.relname, child.relname;

-- 查看分区表统计
SELECT parent.relname AS parent_table,
       COUNT(child.oid) AS partition_count,
       SUM(sys_total_relation_size(child.oid)) AS total_size
FROM sys_inherits
JOIN sys_class parent ON sys_inherits.inhparent = parent.oid
JOIN sys_class child ON sys_inherits.inhrelid = child.oid
GROUP BY parent.relname;
```

---

## 七、角色管理查询

```sql
-- 查看所有角色及其属性
SELECT rolname, rolsuper, rolcreatedb, rolcreaterole, rolinherit, rolcanlogin, rolreplication
FROM sys_roles
WHERE rolname NOT LIKE 'sys_%'
ORDER BY rolname;

-- 查看角色成员关系
SELECT r.rolname AS role,
       m.rolname AS member,
       am.admin_option
FROM sys_auth_members am
JOIN sys_roles r ON am.roleid = r.oid
JOIN sys_roles m ON am.member = m.oid
ORDER BY r.rolname, m.rolname;

-- 查看角色权限明细
SELECT datname,
       sys_get_userbyid(datdba) AS owner,
       datacl
FROM sys_database;
```

---

## 八、版本兼容性说明（V8R6 vs V9）

Kingbase V8R6 与 V9 版本在系统视图、函数和高级特性上存在差异，使用时请注意：

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_statements 列名 | total_time / mean_time | total_exec_time / mean_exec_time | V9重命名了时间相关列 |
| sys_stat_wal 视图 | 不存在 | 存在 | V9新增WAL统计视图 |
| 分区表特性 | 基础分区支持 | 增强分区支持 | V9分区表功能更完善，支持更多分区类型 |
| JSON/JSONB 函数 | 基础函数集 | 增强函数集 | V9新增更多JSON操作函数 |
| 窗口函数 | 基础窗口函数 | 增强窗口函数 | V9支持更多窗口函数和frame子句选项 |

**适配策略**：
- 查询 sys_stat_statements 前先检查版本或列名，避免列不存在报错
- V8R6 使用 total_time / mean_time / stddev_time
- V9 使用 total_exec_time / mean_exec_time / stddev_exec_time
- 高级特性查询需结合版本确认可用性，V9通常支持更多特性
- 分区表、JSON、窗口函数等特性在V9中功能更丰富，语法更灵活
- 本技能以查询参考为主，实际使用前请结合当前版本验证

**版本检测SQL**：
```sql
-- 获取Kingbase版本
SELECT version();

-- 检查sys_stat_statements列名（判断V8R6还是V9风格）
SELECT column_name 
FROM information_schema.columns 
WHERE table_name = 'sys_stat_statements' 
  AND column_name LIKE '%time%'
ORDER BY column_name;
```

## 九、能力边界与关联技能定位

### 本技能定位
高级SQL特性用法参考与兼容性查询技能。提供窗口函数、CTE递归、JSON/JSONB、分区表、角色管理、扩展插件等特性的语法参考与版本兼容性检查。

### 与关联技能的边界划分

各子能力边界如下：

| 子能力 | 定位 | 与其他技能的边界 |
|--------|------|----------------|
| 窗口函数 / CTE / JSON | SQL语法参考 | 纯查询参考，不执行实际业务SQL，不做性能调优 |
| 分区表查询 | 分区结构与统计查询 | 分区管理 / DDL 变更须由DBA在变更工单流程评估 |
| 角色管理查询 | 角色列表与权限查询 | 权限深度扫描与安全基线由专项安全审计评估 |
| 扩展插件查询 | 扩展可用性与安装评估 | 各扩展的具体使用方法走对应专项技能 |

### 异常/深度分析引导路径
- 本技能以查询参考为主，不自动执行DDL，不创建角色/不授权、不安装扩展，不执行版本升级
- 分区表DDL、权限审计、密码策略等深度需求，须由DBA在对应专项流程中评估执行

---

## 十、异常处理

- 若请求的feature_type在当前Kingbase版本中不支持，提示用户版本限制与替代方案。
- 若查询执行失败，捕获异常并提示用户检查实例连接与权限，不向上抛出原始堆栈信息。
- 本技能以查询和用法参考为主，不执行任何变更操作，变更操作须由DBA评估执行。

---

> 适用场景：查询Kingbase高级特性用法、检查特性版本兼容性、获取高级SQL写法参考
