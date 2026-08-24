---
name: "db-kingbase-data-dictionary-gen"
description: "Kingbase数据字典自动生成与评审技能。核心能力：基于information_schema与sys_catalog只读元数据自动生成数据字典，涵盖字段含义、类型、约束、默认值、枚举值、索引与主外键关系，并标注潜在问题。适用场景：接手存量库梳理字段含义、编写数据字典文档、上线前元数据评审。禁用场景：仅读取元数据产出字典文档、不执行写操作、不修改表结构。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "target_schema"
    type: "string"
    required: false
    default: ""
    desc: "目标Schema（为空则全库）"
  - name: "target_table"
    type: "string"
    required: false
    default: ""
    desc: "目标表名（为空则全Schema）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 数据字典自动生成与评审

> 基于 information_schema 与 sys_catalog 只读元数据，自动生成指定库/表的数据字典，涵盖字段含义、类型、约束、默认值、枚举值、索引与主外键关系，并标注潜在问题。仅读取元数据产出字典文档。

---

## 一、数据字典生成推理框架

```
需要生成数据字典
        |
    确定范围
    /           \
  指定表        全Schema
  |             |
查询列信息      遍历所有表
查询约束信息    逐表生成字典
查询索引信息    |
查询注释信息    汇总输出
  |
标注潜在问题
  |
输出数据字典文档
```

### 1.1 数据字典内容矩阵

| 维度 | 来源视图 | 生成内容 |
|------|----------|----------|
| 字段列表 | information_schema.columns | 字段名/类型/长度/可空/默认值 |
| 主键 | sys_constraint | 主键列/约束名 |
| 外键 | sys_constraint | 外键列/引用表/引用列 |
| 唯一约束 | sys_constraint | 唯一列/约束名 |
| 检查约束 | sys_constraint | 约束表达式 |
| 索引 | sys_indexes | 索引名/类型/列/是否唯一 |
| 注释 | sys_description | 表注释/列注释 |
| 枚举值 | 查询DISTINCT | 枚举字段取值范围 |
| 统计 | sys_stat_user_tables | 行数/大小/分析时间 |

---

## 二、核心查询SQL

### 2.1 字段信息查询

```sql
-- 查询表的字段信息（含类型、长度、可空、默认值、注释）
SELECT
    c.ordinal_position AS field_order,
    c.column_name,
    c.data_type,
    c.character_maximum_length AS max_length,
    c.numeric_precision,
    c.numeric_scale,
    c.is_nullable,
    c.column_default,
    col_description((c.table_schema || '.' || c.table_name)::regclass, c.ordinal_position) AS column_comment
FROM information_schema.columns c
WHERE c.table_schema = '{target_schema}'
  AND c.table_name = '{target_table}'
ORDER BY c.ordinal_position;
```

### 2.2 约束信息查询

```sql
-- 查询主键
SELECT
    kcu.column_name,
    tc.constraint_name
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
WHERE tc.table_schema = '{target_schema}'
  AND tc.table_name = '{target_table}'
  AND tc.constraint_type = 'PRIMARY KEY'
ORDER BY kcu.ordinal_position;

-- 查询外键
SELECT
    tc.constraint_name,
    kcu.column_name AS fk_column,
    ccu.table_schema AS ref_schema,
    ccu.table_name AS ref_table,
    ccu.column_name AS ref_column,
    rc.delete_rule,
    rc.update_rule
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
JOIN information_schema.referential_constraints rc
    ON tc.constraint_name = rc.constraint_name
JOIN information_schema.constraint_column_usage ccu
    ON rc.unique_constraint_name = ccu.constraint_name
WHERE tc.table_schema = '{target_schema}'
  AND tc.table_name = '{target_table}'
  AND tc.constraint_type = 'FOREIGN KEY';

-- 查询唯一约束
SELECT
    tc.constraint_name,
    kcu.column_name
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
WHERE tc.table_schema = '{target_schema}'
  AND tc.table_name = '{target_table}'
  AND tc.constraint_type = 'UNIQUE';

-- 查询检查约束
SELECT
    conname AS constraint_name,
    sys_get_constraintdef(oid) AS definition
FROM sys_constraint
WHERE conrelid = '{target_schema}.{target_table}'::regclass
  AND contype = 'c';
```

### 2.3 索引信息查询

```sql
-- 查询索引信息
SELECT
    i.relname AS index_name,
    am.amname AS index_type,
    idx.indisunique AS is_unique,
    idx.indisprimary AS is_primary,
    array_agg(
        a.attname ORDER BY array_position(idx.indkey, a.attnum)
    ) AS index_columns,
    idx.indpred IS NOT NULL AS is_partial
FROM sys_index idx
JOIN sys_class c ON c.oid = idx.indrelid
JOIN sys_class i ON i.oid = idx.indexrelid
JOIN sys_am am ON am.oid = i.relam
JOIN sys_namespace n ON n.oid = c.relnamespace
JOIN sys_attribute a ON a.attrelid = c.oid AND a.attnum = ANY(idx.indkey)
WHERE n.nspname = '{target_schema}'
  AND c.relname = '{target_table}'
GROUP BY i.relname, am.amname, idx.indisunique, idx.indisprimary, idx.indpred
ORDER BY i.relname;
```

### 2.4 表注释与统计信息

```sql
-- 查询表注释
SELECT
    obj_description(c.oid, 'sys_class') AS table_comment
FROM sys_class c
JOIN sys_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = '{target_schema}'
  AND c.relname = '{target_table}';

-- 查询表统计信息
SELECT
    n_live_tup AS row_count,
    sys_size_pretty(sys_total_relation_size(relid)) AS total_size,
    sys_size_pretty(sys_relation_size(relid)) AS table_size,
    sys_size_pretty(sys_indexes_size(relid)) AS index_size,
    last_analyze,
    last_autoanalyze
FROM sys_stat_user_tables
WHERE schemaname = '{target_schema}'
  AND relname = '{target_table}';
```

### 2.5 枚举值查询

```sql
-- 查询疑似枚举字段的取值范围（低基数列）
SELECT
    a.attname AS column_name,
    n.nspname AS schema_name,
    c.relname AS table_name,
    s.n_distinct,
    CASE WHEN abs(s.n_distinct) < 20 THEN '疑似枚举'
         ELSE '非枚举'
    END AS enum_flag
FROM sys_stats s
JOIN sys_class c ON c.oid = s.tablename::regclass
JOIN sys_attribute a ON a.attrelid = c.oid AND a.attname = s.attname
JOIN sys_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = '{target_schema}'
  AND c.relname = '{target_table}'
  AND abs(s.n_distinct) < 20
ORDER BY s.n_distinct;

-- 对疑似枚举列查询取值分布
SELECT {enum_column}, count(*) AS cnt
FROM {target_schema}.{target_table}
GROUP BY {enum_column}
ORDER BY cnt DESC;
```

---

## 三、潜在问题标注

### 3.1 问题检查清单

| 检查项 | 检查方式 | 问题标注 |
|--------|----------|----------|
| 无主键 | sys_constraint无PK | 高风险：无主键表 |
| 无注释 | obj_description为空 | 建议：补充表注释 |
| 列无注释 | col_description为空 | 建议：补充列注释 |
| VARCHAR过长 | character_maximum_length>1000 | 建议：评估是否需TEXT |
| 无默认值NOT NULL | is_nullable=NO且无默认 | 中风险：插入需显式赋值 |
| 外键无索引 | FK列无对应索引 | 中风险：外键查询慢 |
| 枚举值过多 | n_distinct>10且无CHECK | 建议：考虑使用枚举类型 |
| 命名不规范 | 列名含大写或特殊字符 | 建议：统一命名规范 |
| 表无分析统计 | last_analyze为空 | 建议：执行ANALYZE |
| 大表无分区 | n_live_tup>1000万 | 建议：考虑分区表 |

### 3.2 问题检查SQL

```sql
-- 检查无主键的表
SELECT
    n.nspname AS schema_name,
    c.relname AS table_name
FROM sys_class c
JOIN sys_namespace n ON n.oid = c.relnamespace
WHERE n.nspname NOT IN ('sys_catalog','information_schema','sys')
  AND c.relkind = 'r'
  AND NOT EXISTS (
      SELECT 1 FROM sys_constraint con
      WHERE con.conrelid = c.oid AND con.contype = 'p'
  )
ORDER BY n.nspname, c.relname;

-- 检查无注释的表
SELECT
    n.nspname AS schema_name,
    c.relname AS table_name
FROM sys_class c
JOIN sys_namespace n ON n.oid = c.relnamespace
WHERE n.nspname NOT IN ('sys_catalog','information_schema','sys')
  AND c.relkind = 'r'
  AND obj_description(c.oid, 'sys_class') IS NULL;

-- 检查外键无索引的列
SELECT
    n.nspname AS schema_name,
    c.relname AS table_name,
    a.attname AS fk_column
FROM sys_constraint con
JOIN sys_class c ON c.oid = con.conrelid
JOIN sys_namespace n ON n.oid = c.relnamespace
JOIN sys_attribute a ON a.attrelid = c.oid AND a.attnum = ANY(con.conkey)
WHERE con.contype = 'f'
  AND NOT EXISTS (
      SELECT 1 FROM sys_index idx
      WHERE idx.indrelid = c.oid
        AND a.attnum = ANY(idx.indkey)
        AND idx.indisunique = false
  );
```

---

## 四、数据字典输出格式

```markdown
# 数据字典：{schema}.{table}

## 表信息
- 表名：{schema}.{table}
- 表注释：{comment}
- 行数：{row_count}
- 大小：{total_size}
- 主键：{pk_columns}

## 字段列表

| 序号 | 字段名 | 类型 | 可空 | 默认值 | 注释 |
|------|--------|------|------|--------|------|
| 1 | id | bigint | NO | nextval(...) | 主键ID |
| 2 | name | varchar(100) | NO | | 名称 |
| 3 | status | int | NO | 0 | 状态枚举 |

## 索引列表

| 索引名 | 类型 | 列 | 唯一 |
|--------|------|------|------|
| pk_{table} | btree | id | 是 |
| idx_{table}_name | btree | name | 否 |

## 外键关系

| 外键名 | 列 | 引用表 | 引用列 | 删除规则 |
|--------|------|--------|--------|----------|
| fk_{table}_user | user_id | users | id | CASCADE |

## 潜在问题
- [高风险] 表无主键
- [建议] 列{name}无注释
- [中风险] 外键列{fk_col}无索引
```

---

## 五、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-data-dictionary-gen:
- "数据字典" / "字典生成" / "字段说明" / "数据词典"
- "表结构文档" / "字段注释" / "元数据文档"
- "存量库梳理" / "表结构评审" / "元数据评审"
- "表关系图" / "主外键关系" / "索引文档"
```
