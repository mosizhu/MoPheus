---
name: "db-kingbase-data-simple-modify"
description: "Kingbase数据轻量变更技能。核心能力：数据查询与导出方案评估、UPSERT适用性判断(INSERT ON CONFLICT)、批量操作风险评估、事务控制方案评估、数据变更影响范围预判。适用场景：评估数据变更风险、查询数据分布、评估批量操作影响。禁用场景：不直接执行无WHERE的DELETE/UPDATE、不执行TRUNCATE。"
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
    default: ""
    desc: "Schema名称（可选）"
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

# Kingbase 数据轻量变更

> 负责Kingbase数据轻量变更的评估与执行：数据查询与导出方案、UPSERT适用性判断、批量操作风险评估、事务控制、数据变更影响范围预判。本技能支持可控轻量变更，包括安全UPSERT执行、安全批量UPDATE（带WHERE和LIMIT）、安全批量DELETE（带WHERE和LIMIT）。

---

## 一、推理框架：数据变更风险评估链

```
用户需要数据变更/批量操作
    |
    v
[步骤1] 目标表信息采集
    | 表大小、行数、主键/唯一索引情况
    v
[步骤2] 影响范围预判
    | 预估影响行数（使用EXPLAIN或COUNT预估）
    v
[步骤3] 风险评估
    | 影响行数 > 阈值 → 建议分批执行
    | 无主键/唯一索引 → UPSERT不可用
    v
[步骤4] 安全执行（仅小批量）
```

---

## 二、标准化轻量变更能力

### 二.1 变更前安全检查清单
[标准模板]

### 二.2 安全UPSERT执行

```sql
-- 检查目标表是否有主键或唯一索引
SELECT tc.constraint_name, tc.constraint_type, kcu.column_name
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
WHERE tc.table_schema = '<schema_name>'
  AND tc.table_name = '<table_name>'
  AND tc.constraint_type IN ('PRIMARY KEY', 'UNIQUE');

-- 有主键/唯一索引时，可安全执行UPSERT
INSERT INTO <schema_name>.<table_name> (id, name, updated_at)
VALUES (1, 'Alice', NOW())
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    updated_at = EXCLUDED.updated_at;

-- 或者DO NOTHING
INSERT INTO <schema_name>.<table_name> (id, name)
VALUES (1, 'Alice')
ON CONFLICT (id) DO NOTHING;

-- 验证
SELECT * FROM <schema_name>.<table_name> WHERE id = 1;
```

**回滚方案**: 根据业务逻辑执行反向UPDATE/DELETE，或利用事务回滚。

### 二.3 安全批量UPDATE（带WHERE和LIMIT）

```sql
-- 先预估影响行数
EXPLAIN ANALYZE
UPDATE <schema_name>.<table_name>
SET status = 'processed'
WHERE status = 'pending'
  AND created_at < NOW() - INTERVAL '7 days';

-- 安全批量UPDATE（每次1000行）
UPDATE <schema_name>.<table_name>
SET status = 'processed'
WHERE ctid IN (
    SELECT ctid
    FROM <schema_name>.<table_name>
    WHERE status = 'pending'
      AND created_at < NOW() - INTERVAL '7 days'
    LIMIT 1000
);

-- 验证影响行数
GET DIAGNOSTICS row_count = ROW_COUNT;
SELECT row_count;
```

**回滚方案**: 记录UPDATE前后的值，必要时执行反向UPDATE。

### 二.4 安全批量DELETE（带WHERE和LIMIT）

```sql
-- 先预估影响行数
SELECT COUNT(*) AS cnt
FROM <schema_name>.<table_name>
WHERE status = 'archived'
  AND updated_at < NOW() - INTERVAL '30 days';

-- 安全批量DELETE（每次1000行）
DELETE FROM <schema_name>.<table_name>
WHERE ctid IN (
    SELECT ctid
    FROM <schema_name>.<table_name>
    WHERE status = 'archived'
      AND updated_at < NOW() - INTERVAL '30 days'
    LIMIT 1000
);

-- 验证影响行数
GET DIAGNOSTICS row_count = ROW_COUNT;
SELECT row_count;
```

**回滚方案**: DELETE前SELECT备份数据到临时表。

### 二.5 变更后验证
```sql
-- 验证数据一致性
SELECT COUNT(*) AS total_rows,
       COUNT(*) FILTER (WHERE status = 'processed') AS processed_count
FROM <schema_name>.<table_name>;
```

---

## 三、数据分布查询

```sql
-- 查看表行数与数据分布
SELECT schemaname, relname, n_live_tup, n_dead_tup,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS size
FROM sys_stat_user_tables
WHERE schemaname = '<schema_name>' AND relname = '<table_name>';

-- 查看字段值分布（采样）
SELECT <column>, COUNT(*) AS cnt
FROM <schema_name>.<table_name>
GROUP BY <column>
ORDER BY cnt DESC
LIMIT 20;
```

---

## 四、批量操作风险评估

```sql
-- 预估DELETE影响行数
SELECT COUNT(*) AS estimated_rows
FROM <schema_name>.<table_name>
WHERE <condition>;

-- 预估UPDATE影响行数与锁竞争
EXPLAIN (ANALYZE false, COSTS true, FORMAT JSON)
UPDATE <schema_name>.<table_name>
SET <column> = <value>
WHERE <condition>;
```

---

## 五、事务控制方案

```sql
-- 小批量操作建议包裹在事务中
BEGIN;

UPDATE <schema_name>.<table_name>
SET status = 'processed'
WHERE ctid IN (
    SELECT ctid
    FROM <schema_name>.<table_name>
    WHERE status = 'pending'
    LIMIT 1000
);

-- 确认影响行数正确后再COMMIT
-- 若异常则ROLLBACK
COMMIT;
```

---

## 六、兼容模式差异说明（Oracle模式 vs PG模式）

Kingbase支持Oracle兼容模式与PG原生模式两种运行模式，在数据变更操作中SQL语法存在关键差异：

| 项目 | PG模式 | Oracle兼容模式 | 说明 |
|------|--------|---------------|------|
| 大小写折叠 | 标识符默认小写 | 标识符默认大写 | Oracle模式下表名/列名不区分大小写时默认大写，查询系统表需注意 |
| UPSERT语法 | INSERT ... ON CONFLICT | MERGE INTO 或 INSERT ... ON DUPLICATE KEY | Oracle模式需用MERGE替代ON CONFLICT |
| 行物理地址 | ctid | ROWID | 批量UPDATE/DELETE定位行时，Oracle模式使用ROWID伪列 |
| 获取诊断信息 | GET DIAGNOSTICS | SQL%ROWCOUNT 或 DBMS_OUTPUT | Oracle模式可使用SQL%ROWCOUNT等隐式游标变量 |
| 空值排序 | NULLS LAST（默认） | NULLS FIRST（默认） | ORDER BY时空值默认位置不同 |
| 字符串拼接 | \|\| | CONCAT函数或\|\| | Oracle模式空字符串与NULL等价 |
| 分页语法 | LIMIT/OFFSET | ROWNUM 或 FETCH FIRST | Oracle模式支持ROWNUM伪列进行分页 |

**Oracle模式等效SQL示例**：

```sql
-- UPSERT替代：使用MERGE INTO替代ON CONFLICT
MERGE INTO <schema_name>.<table_name> t
USING (SELECT 1 AS id, 'Alice' AS name, SYSDATE AS updated_at FROM DUAL) s
ON (t.id = s.id)
WHEN MATCHED THEN
    UPDATE SET t.name = s.name, t.updated_at = s.updated_at
WHEN NOT MATCHED THEN
    INSERT (id, name, updated_at) VALUES (s.id, s.name, s.updated_at);

-- 批量UPDATE：使用ROWID替代ctid
UPDATE <schema_name>.<table_name>
SET status = 'processed'
WHERE ROWID IN (
    SELECT ROWID
    FROM <schema_name>.<table_name>
    WHERE status = 'pending'
      AND created_at < SYSDATE - INTERVAL '7' DAY
    FETCH FIRST 1000 ROWS ONLY
);

-- 批量DELETE：使用ROWID替代ctid
DELETE FROM <schema_name>.<table_name>
WHERE ROWID IN (
    SELECT ROWID
    FROM <schema_name>.<table_name>
    WHERE status = 'archived'
      AND updated_at < SYSDATE - INTERVAL '30' DAY
    FETCH FIRST 1000 ROWS ONLY
);

-- 获取影响行数：使用SQL%ROWCOUNT（PL/SQL块中）
-- 或执行后使用 GET DIAGNOSTICS（两种模式均支持）
```

**适配策略**：
- 执行数据变更SQL前先确认数据库兼容模式
- PG模式：使用 ON CONFLICT、ctid、GET DIAGNOSTICS、LIMIT/OFFSET
- Oracle模式：使用 MERGE INTO、ROWID、SQL%ROWCOUNT、ROWNUM/FETCH FIRST
- 大小写敏感问题：统一使用小写标识符加双引号或使用大写标识符

**兼容模式检测SQL**：
```sql
-- 查看Kingbase兼容模式
SELECT name, setting FROM sys_settings WHERE name = 'db_dialect';

-- 或通过版本信息判断
SELECT version();
```

---

## 七、异常处理

- 若无主键/唯一索引，禁止执行UPSERT，提示用户先创建唯一约束。
- 若预估影响行数超过1万行，建议分批执行，提供分批方案。
- 若查询执行失败，捕获异常并提示用户检查实例连接与权限，不向上抛出原始堆栈信息。
- 本技能支持可控轻量变更，变更操作前有检查清单、后有验证、回滚方案明确。
- 兼容模式不匹配导致SQL语法错误时，先检测db_dialect，再按对应模式重写SQL。

---

> 适用场景：评估数据变更风险、查询数据分布、评估批量操作影响、安全轻量数据变更
