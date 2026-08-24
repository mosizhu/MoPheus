---
name: "db-kingbase-partition-manage"
description: "Kingbase分区表专项管理技能。核心能力：分区创建/拆分/合并/删除、分区归档策略、分区性能优化、分区维护。适用场景：大表分区管理、按时间归档、查询性能优化。禁用场景：不直接执行分区数据迁移（建议ETL工具）。"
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

# Kingbase 分区表专项管理技能

> 负责Kingbase数据库分区表的创建、拆分、合并、删除、归档等专项管理。

---

## 〇、Kingbase配置文件命名说明

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

---

## 一、推理框架：分区管理决策链

```
分区管理需求
    |
    v
[步骤1] 现有分区诊断
    | 父表/子分区/分区策略
    v
[步骤2] 评估方案
    | 新增/拆分/合并/删除
    v
[步骤3] 业务影响评估
    | 锁表时间/数据量
    v
[步骤4] 执行变更
```

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 父表存在 | sys_inherits | 确认父表 |
| 分区数量 | sys_inherits | 评估规模 |
| 表大小 | sys_total_relation_size | 评估维护窗口 |
| 业务低峰期 | sys_stat_activity | 低峰期执行 |

### 2.2 分区表查询

```sql
-- 查看所有分区表
SELECT parent.relname AS parent_table,
       child.relname AS partition_name,
       sys_get_expr(child.relpartbound, child.oid) AS partition_bound,
       sys_size_pretty(sys_total_relation_size(child.oid)) AS size
FROM sys_inherits
JOIN sys_class parent ON sys_inherits.inhparent = parent.oid
JOIN sys_class child ON sys_inherits.inhrelid = child.oid
WHERE parent.relnamespace = (SELECT oid FROM sys_namespace WHERE nspname = '<schema_name>')
ORDER BY parent.relname, child.relname;

-- 分区表统计
SELECT parent.relname AS parent_table,
       count(child.oid) AS partition_count,
       sys_size_pretty(sum(sys_total_relation_size(child.oid))) AS total_size
FROM sys_inherits
JOIN sys_class parent ON sys_inherits.inhparent = parent.oid
JOIN sys_class child ON sys_inherits.inhrelid = child.oid
WHERE parent.relnamespace = (SELECT oid FROM sys_namespace WHERE nspname = '<schema_name>')
GROUP BY parent.relname;
```

### 2.3 分区创建

#### 2.3.1 创建分区表（PG模式）

```sql
-- 创建RANGE分区表
CREATE TABLE <schema_name>.<table_name> (
    id SERIAL,
    create_date DATE NOT NULL,
    data TEXT
) PARTITION BY RANGE (create_date);

-- 创建初始分区
CREATE TABLE <schema_name>.<table_name>_2024 PARTITION OF <schema_name>.<table_name>
    FOR VALUES FROM ('2024-01-01') TO ('2025-01-01');

-- 创建LIST分区表
CREATE TABLE <schema_name>.<table_name> (
    id SERIAL,
    region TEXT NOT NULL,
    data TEXT
) PARTITION BY LIST (region);

CREATE TABLE <schema_name>.<table_name>_north PARTITION OF <schema_name>.<table_name>
    FOR VALUES IN ('north', 'northeast');

-- 创建HASH分区表
CREATE TABLE <schema_name>.<table_name> (
    id SERIAL,
    data TEXT
) PARTITION BY HASH (id);

CREATE TABLE <schema_name>.<table_name>_h0 PARTITION OF <schema_name>.<table_name>
    FOR VALUES WITH (MODULUS 4, REMAINDER 0);
```

#### 2.3.2 Oracle兼容模式分区

```sql
-- Oracle模式分区语法
CREATE TABLE <schema_name>.<table_name> (
    id NUMBER PRIMARY KEY,
    create_date DATE NOT NULL
)
PARTITION BY RANGE (create_date) (
    PARTITION p2024 VALUES LESS THAN (TO_DATE('2025-01-01', 'YYYY-MM-DD')),
    PARTITION p2025 VALUES LESS THAN (TO_DATE('2026-01-01', 'YYYY-MM-DD')),
    PARTITION pmax VALUES LESS THAN (MAXVALUE)
);
```

### 2.4 新增分区

```sql
-- RANGE分区新增
CREATE TABLE IF NOT EXISTS <schema_name>.<table_name>_2026 PARTITION OF <schema_name>.<table_name>
    FOR VALUES FROM ('2026-01-01') TO ('2027-01-01');

-- LIST分区新增
CREATE TABLE <schema_name>.<table_name>_east PARTITION OF <schema_name>.<table_name>
    FOR VALUES IN ('east', 'east_south');

-- DEFAULT分区（兜底）
CREATE TABLE <schema_name>.<table_name>_default PARTITION OF <schema_name>.<table_name> DEFAULT;
```

### 2.5 拆分分区

```sql
-- RANGE分区拆分（PG11+）
-- ALTER TABLE <schema_name>.<table_name> SPLIT PARTITION <old_partition> AT (<split_value>) INTO (PARTITION <p1>, PARTITION <p2>);

-- Oracle模式
-- ALTER TABLE <schema_name>.<table_name> SPLIT PARTITION pmax AT (TO_DATE('2026-01-01','YYYY-MM-DD')) INTO (PARTITION p2025, PARTITION pmax);
```

### 2.6 删除/剥离分区（严禁裸 DROP TABLE）

> ⛔ **硬红线**：禁止直接使用 `DROP TABLE` 删除分区（将同时删除数据，不可恢复）。删除分区须先 `DETACH PARTITION` 解绑，再按需归档移交，严禁裸 DROP。

```sql
-- 步骤1：先将分区从父表解绑（数据保留，仍可独立访问）
ALTER TABLE <schema_name>.<table_name> DETACH PARTITION <schema_name>.<table_name>_old;

-- 步骤2：解绑后归档移交（可选，将数据转存归档表或导出文件，由人工确认）
-- INSERT INTO <schema_name>.<table_name>_archive SELECT * FROM <schema_name>.<table_name>_old;

-- 步骤3：确认数据已归档/备份后，方可在维护窗口由人工执行删除
--   本技能不自动执行 DROP，删除前必须人工二次确认
-- DROP TABLE <schema_name>.<table_name>_old;
```

### 2.7 分区归档策略

```sql
-- 1. 创建归档表
CREATE TABLE <schema_name>.<table_name>_archive (LIKE <schema_name>.<table_name> INCLUDING ALL);

-- 2. 分离旧分区
ALTER TABLE <schema_name>.<table_name> DETACH PARTITION <schema_name>.<table_name>_2023;

-- 3. 数据迁移（如需长期保存）
-- INSERT INTO <schema_name>.<table_name>_archive SELECT * FROM <schema_name>.<table_name>_2023;

-- 4. 归档移交（严禁裸 DROP）：解绑后的分区先迁至归档表或导出，确认后再处置
INSERT INTO <schema_name>.<table_name>_archive
SELECT * FROM <schema_name>.<table_name>_2023;

-- 5. 确认归档完成后，方可在维护窗口由人工执行删除（须先 DETACH，不可裸 DROP）
--   删除前必须人工确认数据已归档/备份，本技能不自动执行 DROP
-- DROP TABLE <schema_name>.<table_name>_2023;
```

### 2.8 变更后验证

```sql
-- 验证分区表结构
SELECT parent.relname,
       child.relname AS partition,
       sys_get_expr(child.relpartbound, child.oid) AS bound
FROM sys_inherits
JOIN sys_class parent ON sys_inherits.inhparent = parent.oid
JOIN sys_class child ON sys_inherits.inhrelid = child.oid
WHERE parent.relname = '<table_name>'
ORDER BY child.relname;

-- 验证数据完整性
SELECT count(*) FROM <schema_name>.<table_name>;
```

---

## 三、查询/操作SQL章节

### 3.1 分区表数据分布

```sql
-- 各分区数据量
SELECT child.relname AS partition_name,
       sys_stat_user_tables.n_live_tup AS row_count,
       sys_size_pretty(sys_total_relation_size(child.oid)) AS size
FROM sys_inherits
JOIN sys_class parent ON sys_inherits.inhparent = parent.oid
JOIN sys_class child ON sys_inherits.inhrelid = child.oid
LEFT JOIN sys_stat_user_tables ON sys_stat_user_tables.relid = child.oid
WHERE parent.relname = '<table_name>'
ORDER BY child.relname;
```

### 3.2 分区索引检查

```sql
-- 分区表索引情况
SELECT child.relname AS partition,
       i.relname AS index_name,
       pg_get_indexdef(i.oid) AS index_def
FROM sys_inherits
JOIN sys_class parent ON sys_inherits.inhparent = parent.oid
JOIN sys_class child ON sys_inherits.inhrelid = child.oid
LEFT JOIN sys_index x ON x.indrelid = child.oid
LEFT JOIN sys_class i ON x.indexrelid = i.oid
WHERE parent.relname = '<table_name>'
ORDER BY child.relname, i.relname;
```

### 3.3 分区裁剪验证

```sql
-- 验证查询是否走分区裁剪
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM <schema_name>.<table_name>
WHERE create_date BETWEEN '2024-01-01' AND '2024-12-31';
-- 检查执行计划中是否只扫描相关分区
```

### 3.4 大分区表识别

```sql
-- 分区表大小排行
SELECT parent.relname AS parent_table,
       count(child.oid) AS partition_count,
       sys_size_pretty(sum(sys_total_relation_size(child.oid))) AS total_size
FROM sys_inherits
JOIN sys_class parent ON sys_inherits.inhparent = parent.oid
JOIN sys_class child ON sys_inherits.inhrelid = child.oid
WHERE parent.relnamespace = (SELECT oid FROM sys_namespace WHERE nspname = 'public')
GROUP BY parent.relname
ORDER BY sum(sys_total_relation_size(child.oid)) DESC
LIMIT 20;
```

---

## 四、分区策略建议

### 4.1 时间分区粒度选择

| 业务特点 | 推荐粒度 | 备注 |
|---------|---------|------|
| 日志/订单表（量大） | 按月 | 单分区1000万-1亿行 |
| 历史数据 | 按季度/半年 | 降低分区数量 |
| 短期业务表 | 按周 | 高频访问 |
| 业务数据 | 按月 | 平衡查询和管理 |

### 4.2 何时需要分区

| 条件 | 建议 |
|-----|------|
| 单表>10GB | 评估分区 |
| 单表>1亿行 | 强烈建议分区 |
| 历史数据查询多 | 按时间分区 |
| 按地区/业务分库 | 按业务分区 |

### 4.3 归档策略

| 业务类型 | 归档周期 | 归档方式 |
|---------|---------|---------|
| 订单 | 12个月 | DETACH + 压缩存储 |
| 日志 | 3-6个月 | DETACH + 归档 + 人工删除 |
| 历史快照 | 5年 | 异地备份存储 |

---

## 五、版本兼容性说明

| 项目 | V8R6 | V9 | 说明 |
|-----|-----|----|------|
| 声明式分区 | 支持 | 增强 | V9更多特性 |
| PARTITION BY | RANGE/LIST/HASH | 增强 | 兼容 |
| SPLIT PARTITION | 部分 | 完整 | V9更稳定 |
| DETACH PARTITION | 支持 | 支持 | 兼容 |
| 并发分区 | 部分 | 增强 | V9更好 |
| Oracle兼容分区语法 | 支持 | 增强 | V9更多兼容 |

---

## 六、推理总结

本技能聚焦Kingbase分区表管理。核心能力：

1. **分区查询**：表结构、数据分布、索引情况
2. **分区创建**：RANGE/LIST/HASH，PG/Oracle两种模式
3. **分区维护**：新增、拆分、合并、删除
4. **分区归档**：DETACH + 归档移交 + 人工确认删除
5. **性能优化**：分区裁剪验证、索引管理

**变更能力边界**：
- ✅ 可执行：新增/删除分区、DETACH
- ⚠️ 提供方案：SPLIT PARTITION（锁表）
- ❌ 不执行：跨分区数据迁移

> **适用场景**: 大表分区管理、历史数据归档、查询性能优化
