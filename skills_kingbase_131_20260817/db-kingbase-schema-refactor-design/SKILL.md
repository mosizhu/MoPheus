---
name: "db-kingbase-schema-refactor-design"
description: "Kingbase存量表结构重构方案设计技能。核心能力：针对存量表设计重构方案，覆盖字段拆分/合并、类型变更、字段增减、在线DDL工具选型（sys_repack）与执行步骤草案，评估重构对查询与复制的影响。适用场景：大表字段冗余治理、类型不精准导致存储浪费、在线DDL工具选型咨询、重构可行性评估。禁用场景：不连接数据库执行ALTER或在线DDL、不执行数据订正。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "target_table"
    type: "string"
    required: true
    default: ""
    desc: "目标表名（schema.table）"
  - name: "refactor_type"
    type: "string"
    required: false
    default: ""
    desc: "重构类型：split/merge/type_change/trim/all"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 存量表结构重构方案设计

> 针对存量表设计重构方案，覆盖字段拆分/合并、类型变更、字段增减、在线DDL工具选型（sys_repack）与执行步骤草案，评估重构对查询与复制的影响。仅产出重构方案与DDL草案。

---

## 一、重构推理框架

```
表结构问题识别
        |
    分析重构类型
    /     |     \
  字段冗余   类型不精准   表膨胀
  |          |           |
字段拆分   类型变更     字段精简
  |          |           |
评估影响   评估影响     评估影响
  |          |           |
选择工具   选择工具     选择工具
  |          |           |
sys_repack  sys_repack   sys_repack
  |          |           |
输出方案+DDL草案+回滚
```

### 1.1 重构场景矩阵

| 重构类型 | 典型问题 | 重构方案 | 在线工具 | 风险 |
|----------|----------|----------|----------|------|
| 字段拆分 | 一个VARCHAR存了多值 | 拆分为多列 | sys_repack | 中 |
| 字段合并 | 冗余列重复存储 | 合并为单列 | sys_repack | 低 |
| 类型变更 | VARCHAR→INT/INT→BIGINT | ALTER COLUMN TYPE | sys_repack | 中 |
| 字段精简 | 未使用列 | DROP COLUMN | sys_repack | 低 |
| 编码优化 | TEXT→VARCHAR(n) | ALTER COLUMN TYPE | sys_repack | 中 |
| 约束添加 | 缺失NOT NULL/DEFAULT | ADD CONSTRAINT | 分步DDL | 低 |

---

## 二、前置评估查询

```sql
-- 表基本信息
SELECT
    schemaname || '.' || relname AS table_name,
    n_live_tup AS row_count,
    sys_size_pretty(sys_total_relation_size(relid)) AS total_size,
    sys_size_pretty(sys_relation_size(relid)) AS table_size,
    sys_size_pretty(sys_indexes_size(relid)) AS index_size
FROM sys_stat_user_tables
WHERE relname = '{target_table}';

-- 列信息
SELECT
    column_name,
    data_type,
    character_maximum_length,
    numeric_precision,
    numeric_scale,
    is_nullable,
    column_default,
    ordinal_position
FROM information_schema.columns
WHERE table_name = '{target_table}'
ORDER BY ordinal_position;

-- 索引信息
SELECT
    indexname,
    indexdef
FROM sys_indexes
WHERE tablename = '{target_table}'
ORDER BY indexname;

-- 约束信息
SELECT
    conname,
    contype,
    sys_get_constraintdef(oid) AS definition
FROM sys_constraint
WHERE conrelid = '{target_table}'::regclass
ORDER BY conname;

-- 表膨胀情况
SELECT
    n_live_tup,
    n_dead_tup,
    round(n_dead_tup::numeric / nullif(n_live_tup, 0) * 100, 2) AS dead_pct,
    last_vacuum,
    last_autovacuum
FROM sys_stat_user_tables
WHERE relname = '{target_table}';
```

---

## 三、字段拆分重构方案

### 3.1 场景：VARCHAR存了多值需拆分

```sql
-- 场景：full_name列存了"姓 名"，需拆分为first_name和last_name

-- 步骤1：添加新列（NULL，1级锁不阻塞）
ALTER TABLE {schema}.{table} ADD COLUMN first_name varchar(50);
ALTER TABLE {schema}.{table} ADD COLUMN last_name varchar(50);

-- 步骤2：批量回填数据（分批UPDATE）
UPDATE {schema}.{table}
SET first_name = split_part(full_name, ' ', 1),
    last_name = split_part(full_name, ' ', 2)
WHERE id IN (
    SELECT id FROM {schema}.{table}
    WHERE first_name IS NULL
    LIMIT 10000
);

-- 步骤3：设置默认值
ALTER TABLE {schema}.{table} ALTER COLUMN first_name SET NOT NULL;
ALTER TABLE {schema}.{table} ALTER COLUMN last_name SET NOT NULL;

-- 步骤4：创建索引（CONCURRENTLY）
CREATE INDEX CONCURRENTLY idx_{table}_first_name ON {schema}.{table}(first_name);

-- 步骤5：删除旧列（可选，或保留兼容）
-- ALTER TABLE {schema}.{table} DROP COLUMN full_name;

-- 回滚方案：
-- ALTER TABLE {schema}.{table} DROP COLUMN first_name;
-- ALTER TABLE {schema}.{table} DROP COLUMN last_name;
```

---

## 四、类型变更重构方案

### 4.1 场景：VARCHAR→INT或INT→BIGINT

```sql
-- 场景：id列从INT改为BIGINT（自增ID即将溢出）

-- 方案A：使用sys_repack在线变更
-- 步骤1：创建新表
CREATE TABLE {schema}.{table}_new (LIKE {schema}.{table} INCLUDING ALL);
ALTER TABLE {schema}.{table}_new ALTER COLUMN id TYPE bigint;

-- 步骤2：使用sys_repack在线重建
sys_repack -h {host} -p {port} -U {user} -d {db} \
    --table={schema}.{table} --jobs=2

-- 方案B：分步DDL（适合中等表）
-- 步骤1：添加新列（bigINT类型）
ALTER TABLE {schema}.{table} ADD COLUMN id_new bigint;

-- 步骤2：批量回填
UPDATE {schema}.{table} SET id_new = id WHERE id IN (
    SELECT id FROM {schema}.{table} WHERE id_new IS NULL LIMIT 10000
);

-- 步骤3：创建索引
CREATE INDEX CONCURRENTLY idx_{table}_id_new ON {schema}.{table}(id_new);

-- 步骤4：切换主键（需短暂停写）
BEGIN;
ALTER TABLE {schema}.{table} DROP CONSTRAINT {pk_name};
ALTER TABLE {schema}.{table} DROP COLUMN id;
ALTER TABLE {schema}.{table} RENAME COLUMN id_new TO id;
ALTER TABLE {schema}.{table} ADD PRIMARY KEY (id);
COMMIT;

-- 回滚：从备份恢复
```

---

## 五、重构影响评估

### 5.1 查询影响评估

```sql
-- 检查依赖该表的视图
SELECT
    schemaname,
    viewname,
    definition
FROM sys_views
WHERE definition LIKE '%{target_table}%';

-- 检查依赖该表的外键
SELECT
    tc.table_name AS child_table,
    kcu.column_name AS child_column,
    ccu.table_name AS parent_table,
    ccu.column_name AS parent_column,
    tc.constraint_name
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu ON tc.constraint_name = kcu.constraint_name
JOIN information_schema.constraint_column_usage ccu ON tc.constraint_name = ccu.constraint_name
WHERE ccu.table_name = '{target_table}'
  AND tc.constraint_type = 'FOREIGN KEY';

-- 检查依赖该表的函数/存储过程
SELECT
    n.nspname AS schema,
    p.proname AS function_name,
    sys_get_function_arguments(p.oid) AS args
FROM sys_proc p
JOIN sys_namespace n ON n.oid = p.pronamespace
WHERE prosrc LIKE '%{target_table}%';
```

### 5.2 复制影响评估

```sql
-- 检查复制状态
SELECT
    application_name,
    state,
    sync_state,
    sent_lsn - replay_lsn AS lag_bytes
FROM sys_stat_replication;

-- 评估sys_repack对复制的影响
-- sys_repack会创建影子表并触发大量WAL，可能增大复制延迟
-- 建议：低峰期执行，监控复制延迟
```

---

## 六、重构方案输出模板

```json
{
  "skill": "db-kingbase-schema-refactor-design",
  "table": "{schema}.{table}",
  "refactor_type": "type_change",
  "current_structure": "...",
  "target_structure": "...",
  "ddl_draft": [
    "ALTER TABLE ... ADD COLUMN ...",
    "UPDATE ... SET ... WHERE ...",
    "CREATE INDEX CONCURRENTLY ...",
    "ALTER TABLE ... DROP COLUMN ..."
  ],
  "tool": "sys_repack",
  "impact": {
    "views": ["view1", "view2"],
    "foreign_keys": ["fk1"],
    "functions": ["func1"],
    "replication_lag": "可能增大"
  },
  "rollback": "从备份恢复或逆向DDL",
  "estimated_time": "30分钟"
}
```

---

## 七、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-schema-refactor-design:
- "表重构" / "表结构重构" / "字段拆分" / "字段合并"
- "类型变更" / "改字段类型" / "VARCHAR转INT"
- "字段冗余" / "存储浪费" / "类型不精准"
- "sys_repack" / "在线DDL" / "在线表重构"
```
