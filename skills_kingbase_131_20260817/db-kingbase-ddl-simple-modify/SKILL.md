---
name: "db-kingbase-ddl-simple-modify"
description: "Kingbase表结构轻量变更技能。核心能力：DDL风险评估查询、分区管理查询、索引创建方案评估、VACUUM/ANALYZE方案评估、表膨胀检测。适用场景：评估DDL风险、查询分区适用性、索引添加方案评估、表膨胀检测。禁用场景：不直接执行大表DDL、不执行DROP TABLE/DROP DATABASE。"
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
  - name: "schema_name"
    type: "string"
    required: false
    default: "public"
    desc: "Schema名称（可选，默认public）"
  - name: "table_name"
    type: "string"
    required: false
    default: ""
    desc: "表名（可选）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 表结构轻量变更

> 负责Kingbase表结构轻量变更的评估与执行：DDL风险评估、分区管理查询、索引创建方案、VACUUM/ANALYZE执行、表膨胀检测。本技能支持可控轻量变更，包括小表加列/加索引（CONCURRENTLY）、VACUUM ANALYZE执行、表膨胀评估。

---

## 一、推理框架：DDL风险评估链

```
用户需要表结构变更/索引创建/表膨胀检测
    |
    v
[步骤1] 目标对象信息采集
    | 表大小、行数、索引情况、依赖关系
    v
[步骤2] 风险评估
    | 大表 (>1GB) → 建议低峰期执行，使用CONCURRENTLY
    | 有依赖对象 → 检查外键、视图、触发器
    v
[步骤3] 方案输出
    | 小表 → 可直接执行轻量DDL
    | 大表 → 提供维护窗口方案，不自动执行
    v
[步骤4] 执行轻量变更（仅小表）
```

---

## 二、标准化轻量变更能力

### 二.1 变更前安全检查清单
[标准模板]

### 二.2 小表加列

```sql
-- 查看目标表大小
SELECT schemaname, relname,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS total_size,
       n_live_tup AS row_count
FROM sys_stat_user_tables
WHERE schemaname = '<schema_name>' AND relname = '<table_name>';

-- 若表小于100MB，可安全加列
ALTER TABLE <schema_name>.<table_name> ADD COLUMN new_column VARCHAR(100);

-- 验证
SELECT column_name, data_type
FROM information_schema.columns
WHERE table_schema = '<schema_name>' AND table_name = '<table_name>';
```

**回滚**: `ALTER TABLE <schema_name>.<table_name> DROP COLUMN new_column;`

### 二.3 索引创建（使用CONCURRENTLY）

```sql
-- 检查表大小与现有索引
SELECT schemaname, relname,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS total_size,
       (SELECT COUNT(*) FROM sys_indexes WHERE schemaname = '<schema_name>' AND tablename = '<table_name>') AS idx_count
FROM sys_stat_user_tables
WHERE schemaname = '<schema_name>' AND relname = '<table_name>';

-- 创建索引（不阻塞读写）
CREATE INDEX CONCURRENTLY idx_<table_name>_<column>
ON <schema_name>.<table_name> (<column>);

-- 验证
SELECT indexname, indexdef
FROM sys_indexes
WHERE schemaname = '<schema_name>' AND tablename = '<table_name>';
```

**回滚**: `DROP INDEX CONCURRENTLY <schema_name>.idx_<table_name>_<column>;`

### 二.4 VACUUM ANALYZE执行

```sql
-- 查看表膨胀情况（死元组比例）
SELECT schemaname, relname,
       n_live_tup,
       n_dead_tup,
       ROUND(n_dead_tup::numeric / NULLIF(n_live_tup + n_dead_tup, 0) * 100, 2) AS dead_pct,
       last_vacuum,
       last_autovacuum,
       last_analyze,
       last_autoanalyze
FROM sys_stat_user_tables
WHERE schemaname = '<schema_name>' AND relname = '<table_name>';

-- 执行VACUUM ANALYZE（不阻塞读写）
VACUUM ANALYZE <schema_name>.<table_name>;

-- 验证
SELECT relname, n_live_tup, n_dead_tup, last_vacuum, last_analyze
FROM sys_stat_user_tables
WHERE schemaname = '<schema_name>' AND relname = '<table_name>';
```

### 二.5 表膨胀评估

```sql
-- 查看死元组比例高的表（膨胀严重）
SELECT schemaname, relname,
       n_live_tup,
       n_dead_tup,
       ROUND(n_dead_tup::numeric / NULLIF(n_live_tup + n_dead_tup, 0) * 100, 2) AS dead_pct,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS size
FROM sys_stat_user_tables
WHERE n_dead_tup > 1000
ORDER BY dead_pct DESC
LIMIT 20;
```

### 二.6 变更后验证
```sql
SELECT schemaname, relname,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS size,
       (SELECT COUNT(*) FROM sys_indexes WHERE schemaname = '<schema_name>' AND tablename = '<table_name>') AS idx_count
FROM sys_stat_user_tables
WHERE schemaname = '<schema_name>' AND relname = '<table_name>';
```

---

## 三、分区管理查询

```sql
-- 查看分区表列表
SELECT schemaname, tablename, tableowner
FROM sys_tables
WHERE schemaname = '<schema_name>'
  AND tablename IN (
      SELECT inhrelid::regclass::text
      FROM sys_inherits
  );

-- 查看分区表详情
SELECT parent.relname AS parent_table,
       child.relname AS partition_name,
       sys_get_expr(child.relpartbound, child.oid) AS partition_bound
FROM sys_inherits
JOIN sys_class parent ON sys_inherits.inhparent = parent.oid
JOIN sys_class child ON sys_inherits.inhrelid = child.oid
WHERE parent.relnamespace = (SELECT oid FROM sys_namespace WHERE nspname = '<schema_name>');
```

---

## 四、索引方案评估

```sql
-- 查看表上现有索引
SELECT schemaname, tablename, indexname, indexdef
FROM sys_indexes
WHERE schemaname = '<schema_name>' AND tablename = '<table_name>'
ORDER BY indexname;

-- 查看索引使用效率
SELECT schemaname, relname, indexrelname,
       idx_scan, idx_tup_read, idx_tup_fetch
FROM sys_stat_user_indexes
WHERE schemaname = '<schema_name>' AND relname = '<table_name>'
ORDER BY idx_scan DESC;

-- 查看未使用索引（可考虑清理）
SELECT schemaname, relname, indexrelname, idx_scan
FROM sys_stat_user_indexes
WHERE idx_scan = 0
  AND schemaname NOT IN ('sys_catalog', 'information_schema')
ORDER BY sys_relation_size(indexrelid) DESC
LIMIT 20;
```

---

## 五、兼容模式差异说明（Oracle模式 vs PG模式）

Kingbase支持Oracle兼容模式与PG原生模式两种运行模式，在DDL操作中SQL语法和对象命名存在关键差异：

| 项目 | PG模式 | Oracle兼容模式 | 说明 |
|------|--------|---------------|------|
| 大小写折叠 | 标识符默认小写 | 标识符默认大写 | Oracle模式下表名/列名/索引名不区分大小写时默认大写，查询系统表需注意名称匹配 |
| 分区表语法 | 标准PG分区语法（PARTITION BY RANGE/LIST/HASH） | 支持Oracle分区语法（PARTITION BY RANGE + PARTITIONS） | Oracle模式兼容更多Oracle风格分区语法 |
| 索引命名规范 | 小写命名，如idx_table_col | 大写命名，如IDX_TABLE_COL | Oracle模式下未加引号的标识符自动转为大写 |
| 数据类型别名 | SERIAL/BIGSERIAL | NUMBER/VARCHAR2/DATE | Oracle模式支持NUMBER、VARCHAR2、DATE等Oracle类型 |
| 行物理地址 | ctid | ROWID | Oracle模式使用ROWID伪列，PG模式使用ctid |
| 空值排序 | NULLS LAST（默认） | NULLS FIRST（默认） | ORDER BY时空值位置不同 |
| 分页语法 | LIMIT/OFFSET | ROWNUM 或 FETCH FIRST | Oracle模式支持ROWNUM伪列 |

**Oracle模式DDL注意事项**：

```sql
-- 查看对象名称差异：
-- PG模式下表名默认为小写，Oracle模式下默认为大写
-- 建表时不使用双引号则按模式默认大小写折叠

-- 分区表语法差异示例
-- PG模式标准写法
CREATE TABLE orders (
    order_id SERIAL PRIMARY KEY,
    order_date DATE NOT NULL,
    amount NUMERIC(10,2)
) PARTITION BY RANGE (order_date);

-- Oracle模式兼容写法
CREATE TABLE ORDERS (
    ORDER_ID NUMBER PRIMARY KEY,
    ORDER_DATE DATE NOT NULL,
    AMOUNT NUMBER(10,2)
) PARTITION BY RANGE (ORDER_DATE) (
    PARTITION P2024 VALUES LESS THAN (TO_DATE('2025-01-01', 'YYYY-MM-DD'))
);

-- 索引命名注意：Oracle模式下索引名默认大写
-- 查询系统表时需注意名称大小写匹配
SELECT indexname, indexdef
FROM sys_indexes
WHERE schemaname = '<schema_name>' 
  AND tablename = UPPER('<table_name>')  -- Oracle模式需使用大写表名
ORDER BY indexname;
```

**适配策略**：
- 执行DDL前先确认数据库兼容模式
- PG模式：使用小写标识符、标准PG分区语法、SERIAL类型
- Oracle模式：注意大小写折叠（默认大写）、兼容Oracle分区语法、使用NUMBER/VARCHAR2类型
- 跨模式兼容建议：统一使用双引号包裹标识符，确保大小写一致
- 分区表操作前需确认目标模式的分区语法支持情况

**兼容模式检测SQL**：
```sql
-- 查看Kingbase兼容模式
SELECT name, setting FROM sys_settings WHERE name = 'db_dialect';

-- 或通过版本信息判断
SELECT version();
```

---

## 六、异常处理

- 若表大小超过1GB，标记为大表，提供维护窗口方案，不自动执行DDL。
- 若CREATE INDEX CONCURRENTLY失败（如唯一索引冲突），降级为普通CREATE INDEX并提示需要维护窗口。
- 若查询执行失败，捕获异常并提示用户检查实例连接与权限，不向上抛出原始堆栈信息。
- 本技能支持可控轻量变更，变更操作前有检查清单、后有验证、回滚方案明确。
- 兼容模式不匹配导致对象不存在或语法错误时，先检测db_dialect，再按对应模式调整对象名称大小写与语法。

---

> 适用场景：评估DDL风险、查询分区适用性、索引添加方案评估、表膨胀检测、轻量DDL执行
