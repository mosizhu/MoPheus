---
name: "db-kingbase-index-optimization"
description: "Kingbase索引优化专项技能。核心能力：未使用索引识别、索引膨胀检测、索引重建、索引建议生成、复合索引优化。适用场景：索引清理、性能优化、索引膨胀治理、查询性能调优。禁用场景：不直接执行生产环境大索引重建（建议维护窗口）。"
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
    desc: "Schema名称（默认public）"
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

# Kingbase 索引优化专项技能

> 负责Kingbase数据库索引的优化工作：未使用索引识别、索引膨胀检测、索引重建、索引建议生成。

---

## 〇、Kingbase配置文件命名说明

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

---

## 一、推理框架：索引优化决策链

```
索引优化需求
    |
    v
[步骤1] 索引现状分析
    | 数量/大小/使用率
    v
[步骤2] 问题识别
    | 未使用/冗余/膨胀
    v
[步骤3] 优化方案
    | 清理/重建/新增
    v
[步骤4] 执行变更
```

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 索引状态 | sys_stat_user_indexes | 评估 |
| 锁情况 | sys_locks | 无长持锁 |
| 业务低峰期 | sys_stat_activity | 低峰 |

### 2.2 索引现状分析

```sql
-- 索引使用情况
SELECT schemaname, relname, indexrelname,
       idx_scan, idx_tup_read, idx_tup_fetch,
       sys_size_pretty(sys_relation_size(indexrelid)) AS index_size
FROM sys_stat_user_indexes
WHERE schemaname = '<schema_name>'
ORDER BY idx_scan DESC;
```

### 2.3 未使用索引识别

```sql
-- 长期未使用的索引（候选删除）
SELECT schemaname, relname, indexrelname,
       idx_scan,
       sys_size_pretty(sys_relation_size(indexrelid)) AS index_size
FROM sys_stat_user_indexes
WHERE schemaname NOT IN ('sys_catalog', 'information_schema')
  AND idx_scan = 0
ORDER BY sys_relation_size(indexrelid) DESC
LIMIT 20;
```

### 2.4 冗余索引识别

```sql
-- 冗余索引检测
SELECT
    s.schemaname, s.relname, s.indexrelname,
    a.attname AS column_name,
    sys_size_pretty(sys_relation_size(s.indexrelid)) AS size,
    pg_get_indexdef(s.indexrelid) AS index_def
FROM sys_stat_user_indexes s
JOIN sys_index i ON s.indexrelid = i.indexrelid
JOIN sys_attribute a ON a.attrelid = s.indexrelid AND a.attnum = ANY(i.indkey)
WHERE s.schemaname = '<schema_name>'
ORDER BY s.relname, s.indexrelname, a.attnum;
```

### 2.5 索引创建（CONCURRENTLY不阻塞）

```sql
-- 创建B-Tree索引
CREATE INDEX CONCURRENTLY idx_<table>_<col>
ON <schema_name>.<table_name> (column_name);

-- 复合索引
CREATE INDEX CONCURRENTLY idx_<table>_a_b
ON <schema_name>.<table_name> (col_a, col_b);

-- 部分索引
CREATE INDEX CONCURRENTLY idx_<table>_active
ON <schema_name>.<table_name> (id)
WHERE status = 'active';

-- 唯一索引
CREATE UNIQUE INDEX CONCURRENTLY idx_<table>_unique
ON <schema_name>.<table_name> (uk_column);

-- GIN索引（JSONB、全文搜索）
CREATE INDEX CONCURRENTLY idx_<table>_gin
ON <schema_name>.<table_name> USING GIN (jsonb_column);

-- BRIN索引（时序数据）
CREATE INDEX CONCURRENTLY idx_<table>_brin
ON <schema_name>.<table_name> USING BRIN (create_time);
```

### 2.6 索引删除

```sql
-- 普通删除（短时锁）
-- DROP INDEX <schema_name>.idx_name;

-- 并发删除（不阻塞）
DROP INDEX CONCURRENTLY <schema_name>.idx_name;
```

### 2.7 索引重建

```sql
-- 重建索引（不锁表，但需IO）
REINDEX INDEX CONCURRENTLY <schema_name>.idx_name;

-- 重建表的所有索引
REINDEX TABLE CONCURRENTLY <schema_name>.<table_name>;

-- 重建schema的所有索引
REINDEX SCHEMA <schema_name>;
```

### 2.8 变更后验证

```sql
-- 验证索引是否被使用
SELECT indexrelname, idx_scan, idx_tup_read
FROM sys_stat_user_indexes
WHERE indexrelname = 'idx_name';

-- 验证表大小
SELECT sys_size_pretty(sys_total_relation_size('<schema_name>.<table_name>')) AS table_size;
```

---

## 三、查询/操作SQL章节

### 3.1 索引效率排行

```sql
-- 高效索引（高扫描次数）
SELECT schemaname, relname, indexrelname,
       idx_scan, idx_tup_read, idx_tup_fetch,
       CASE WHEN idx_scan = 0 THEN 0
            ELSE round(idx_tup_read::numeric / idx_scan, 2)
       END AS avg_tup_per_scan,
       sys_size_pretty(sys_relation_size(indexrelid)) AS size
FROM sys_stat_user_indexes
WHERE idx_scan > 0
ORDER BY idx_scan DESC
LIMIT 20;
```

### 3.2 索引膨胀检测

```sql
-- 索引膨胀（实际数据量 vs 索引大小）
-- 注: Kingbase无直接膨胀率函数，需通过以下方式估算
SELECT s.schemaname, s.relname, s.indexrelname,
       s.idx_scan,
       sys_size_pretty(sys_relation_size(s.indexrelid)) AS index_size,
       pg_get_indexdef(s.indexrelid) AS index_def
FROM sys_stat_user_indexes s
WHERE s.schemaname = '<schema_name>'
  AND sys_relation_size(s.indexrelid) > 10485760  -- >10MB
ORDER BY sys_relation_size(s.indexrelid) DESC;
```

### 3.3 重复索引检测

```sql
-- 重复索引（同列集）
SELECT
    a.indexrelname AS index_a,
    b.indexrelname AS index_b,
    a.relname,
    pg_get_indexdef(a.indexrelid) AS def_a,
    pg_get_indexdef(b.indexrelid) AS def_b
FROM sys_stat_user_indexes a
JOIN sys_stat_user_indexes b
    ON a.relname = b.relname
    AND a.indexrelname < b.indexrelname
    AND a.schemaname = b.schemaname
WHERE a.schemaname = '<schema_name>'
  AND (
      -- 列集相同
      SELECT array_agg(attname ORDER BY attnum)
      FROM pg_attribute
      WHERE attrelid = a.indexrelid
  ) = (
      SELECT array_agg(attname ORDER BY attnum)
      FROM pg_attribute
      WHERE attrelid = b.indexrelid
  );
```

### 3.4 表扫描分析

```sql
-- 高全表扫描的表（索引缺失）
SELECT schemaname, relname,
       seq_scan, seq_tup_read,
       idx_scan, idx_tup_fetch,
       CASE WHEN seq_scan > idx_scan THEN '建议增加索引'
            ELSE '正常' END AS advice
FROM sys_stat_user_tables
WHERE schemaname = '<schema_name>'
  AND n_live_tup > 1000
  AND seq_scan > 0
ORDER BY seq_tup_read DESC
LIMIT 20;
```

### 3.5 索引占用空间

```sql
-- 单表索引占用TOP
SELECT relname, count(*) AS idx_count,
       sys_size_pretty(sum(sys_relation_size(indexrelid))) AS total_idx_size
FROM sys_stat_user_indexes
WHERE schemaname = '<schema_name>'
GROUP BY relname
ORDER BY sum(sys_relation_size(indexrelid)) DESC
LIMIT 20;
```

---

## 四、索引优化建议矩阵

### 4.1 索引类型选择

| 查询场景 | 推荐索引类型 |
|---------|------------|
| 等值查询、范围查询 | B-Tree |
| JSONB、全文搜索 | GIN |
| 时序数据、范围大 | BRIN |
| 多维数据 | GiST |
| 大表COUNT | 部分索引 |
| 频繁UPDATE | 减少索引数量 |

### 4.2 索引清理建议

| idx_scan | 建议 |
|---------|------|
| = 0（长期） | 评估删除 |
| < 50（长期） | 保留观察 |
| > 1000 | 高效，保留 |

### 4.3 索引膨胀治理

| 膨胀程度 | 建议 |
|---------|------|
| 轻微 | 不处理 |
| 中度（>50%） | REINDEX CONCURRENTLY |
| 严重 | 维护窗口REINDEX |

---

## 五、版本兼容性说明

| 项目 | V8R6 | V9 | 说明 |
|-----|-----|----|------|
| B-Tree | 支持 | 支持 | 兼容 |
| GIN | 支持 | 增强 | V9更多类型 |
| BRIN | 支持 | 增强 | V9更好 |
| GiST | 支持 | 支持 | 兼容 |
| CREATE INDEX CONCURRENTLY | 支持 | 支持 | 兼容 |
| REINDEX CONCURRENTLY | 支持 | 支持 | 兼容 |
| 部分索引 | 支持 | 支持 | 兼容 |

---

## 六、推理总结

本技能聚焦Kingbase索引优化。核心能力：

1. **索引分析**：使用率、大小、效率
2. **未使用索引识别**：候选删除清单
3. **冗余索引检测**：重复索引识别
4. **索引创建**：CONCURRENTLY不阻塞
5. **索引重建**：REINDEX CONCURRENTLY

**变更能力边界**：
- ✅ 可执行：CONCURRENTLY创建/删除索引
- ⚠️ 提供方案：REINDEX（IO密集，建议维护窗口）
- ❌ 不执行：业务高峰期索引变更

> **适用场景**: 索引清理、性能优化、索引膨胀治理
