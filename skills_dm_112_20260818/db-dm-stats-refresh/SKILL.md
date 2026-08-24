---


name: "db-dm-stats-refresh"
description: "达梦统计信息刷新与直方图维护技能。核心能力：执行DBMS_STATS.GATHER_TABLE_STATS/GATHER_SCHEMA_STATS、SP_ANALYZE_TABLE刷新表统计信息，创建/删除列直方图。适用场景：优化器因统计信息过期导致选错执行计划时刷新、为倾斜列建立直方图。禁用场景：不修改表结构、不修改数据、非破坏性可回滚。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦数据库实例地址（host:port）"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦 统计信息刷新与直方图维护

执行达梦数据库的统计信息刷新操作，包括表级和Schema级统计信息收集、直方图创建与删除，为优化器提供准确的统计信息。

## 核心能力
- 执行GATHER_TABLE_STATS收集表统计信息
- 执行GATHER_SCHEMA_STATS收集Schema统计信息
- 使用SP_ANALYZE_TABLE分析表
- 创建/删除列直方图（HISTOGRAM）
- 控制采样比例和级联收集索引统计

## 适用场景
- 优化器因统计信息过期导致选错执行计划
- 为倾斜列建立直方图提升基数估算
- 大表数据量变化后刷新统计信息
- 批量数据导入后更新统计信息

## 禁用场景
- 非破坏性操作，不影响表结构和数据
- 不执行OPTIMIZE/碎片整理
- 不在业务高峰期对大表执行统计信息收集
- 不修改表结构、不修改数据
- 可回滚（重新收集或删除直方图恢复）

## 查询统计信息现状

```sql
-- 查询表统计信息是否过期
SELECT OWNER,
       TABLE_NAME,
       NUM_ROWS,
       BLOCKS,
       LAST_ANALYZED,
       SAMPLE_SIZE
  FROM DBA_TABLES
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME';

-- 查询列统计信息
SELECT OWNER,
       TABLE_NAME,
       COLUMN_NAME,
       NUM_DISTINCT,
       NUM_NULLS,
       DENSITY,
       LOW_VALUE,
       HIGH_VALUE,
       HISTOGRAM,
       LAST_ANALYZED
  FROM DBA_TAB_COL_STATISTICS
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME'
 ORDER BY COLUMN_NAME;

-- 查询索引统计信息
SELECT OWNER,
       INDEX_NAME,
       TABLE_NAME,
       BLEVEL,
       LEAF_BLOCKS,
       DISTINCT_KEYS,
       CLUSTERING_FACTOR,
       NUM_ROWS,
       LAST_ANALYZED
  FROM DBA_IND_STATISTICS
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME';
```

## 收集表统计信息

```sql
-- 方式1: 使用DBMS_STATS.GATHER_TABLE_STATS
-- 参数说明：
--   ownname: Schema名
--   tabname: 表名
--   estimate_percent: 采样比例（1-100，或DBMS_STATS.AUTO_SAMPLE_SIZE）
--   method_opt: 统计方法（FOR ALL COLUMNS / FOR COLUMNS <col> SIZE N）
--   cascade: 是否级联收集索引统计（TRUE/FALSE）
--   degree: 并行度

CALL DBMS_STATS.GATHER_TABLE_STATS(
  ownname => 'SCHEMA_NAME',
  tabname => 'TABLE_NAME',
  estimate_percent => 100,
  method_opt => 'FOR ALL COLUMNS SIZE 1',
  cascade => TRUE,
  degree => 4
);

-- 方式2: 使用SP_ANALYZE_TABLE（达梦内置过程）
CALL SP_ANALYZE_TABLE(
  'SCHEMA_NAME.TABLE_NAME',
  100,  -- 采样百分比
  TRUE  -- 级联收集索引
);
```

## 收集Schema统计信息

```sql
-- 收集整个Schema的统计信息
CALL DBMS_STATS.GATHER_SCHEMA_STATS(
  ownname => 'SCHEMA_NAME',
  estimate_percent => 30,
  method_opt => 'FOR ALL COLUMNS SIZE AUTO',
  cascade => TRUE,
  degree => 4
);

-- 收集指定Schema下部分表统计信息（低峰期执行）
-- 建议逐表执行以控制影响范围
```

## 创建列直方图

```sql
-- 为倾斜列创建直方图（提升基数估算准确性）
-- SIZE: 直方图桶数（1-254），或SIZE AUTO自动选择

-- 为单列创建直方图
CALL DBMS_STATS.GATHER_TABLE_STATS(
  ownname => 'SCHEMA_NAME',
  tabname => 'TABLE_NAME',
  method_opt => 'FOR COLUMNS STATUS_COLUMN SIZE 254',
  cascade => TRUE
);

-- 为多列创建直方图
CALL DBMS_STATS.GATHER_TABLE_STATS(
  ownname => 'SCHEMA_NAME',
  tabname => 'TABLE_NAME',
  method_opt => 'FOR COLUMNS COL1 SIZE 254, FOR COLUMNS COL2 SIZE 100',
  cascade => TRUE
);

-- 查询直方图信息
SELECT COLUMN_NAME,
       HISTOGRAM,
       NUM_BUCKETS,
       LAST_ANALYZED
  FROM DBA_TAB_COL_STATISTICS
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME'
   AND HISTOGRAM != 'NONE';
```

## 删除直方图

```sql
-- 删除列直方图（恢复为默认统计）
CALL DBMS_STATS.GATHER_TABLE_STATS(
  ownname => 'SCHEMA_NAME',
  tabname => 'TABLE_NAME',
  method_opt => 'FOR COLUMNS STATUS_COLUMN SIZE 1',
  cascade => TRUE
);

-- 删除所有列的直方图
CALL DBMS_STATS.GATHER_TABLE_STATS(
  ownname => 'SCHEMA_NAME',
  tabname => 'TABLE_NAME',
  method_opt => 'FOR ALL COLUMNS SIZE 1',
  cascade => TRUE
);
```

## 控制采样比例

```sql
-- 小表（<100万行）：全量采样
CALL DBMS_STATS.GATHER_TABLE_STATS(
  ownname => 'SCHEMA_NAME',
  tabname => 'TABLE_NAME',
  estimate_percent => 100,
  cascade => TRUE
);

-- 中表（100万-1亿行）：30%采样
CALL DBMS_STATS.GATHER_TABLE_STATS(
  ownname => 'SCHEMA_NAME',
  tabname => 'TABLE_NAME',
  estimate_percent => 30,
  cascade => TRUE
);

-- 大表（>1亿行）：自动采样
CALL DBMS_STATS.GATHER_TABLE_STATS(
  ownname => 'SCHEMA_NAME',
  tabname => 'TABLE_NAME',
  estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
  cascade => TRUE,
  degree => 8
);
```

## 验证统计信息

```sql
-- 验证表统计信息已更新
SELECT OWNER,
       TABLE_NAME,
       NUM_ROWS,
       BLOCKS,
       LAST_ANALYZED,
       SAMPLE_SIZE
  FROM DBA_TABLES
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME';

-- 验证列统计信息
SELECT COLUMN_NAME,
       NUM_DISTINCT,
       DENSITY,
       HISTOGRAM,
       LAST_ANALYZED
  FROM DBA_TAB_COL_STATISTICS
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME';

-- 验证索引统计信息
SELECT INDEX_NAME,
       BLEVEL,
       LEAF_BLOCKS,
       DISTINCT_KEYS,
       CLUSTERING_FACTOR,
       NUM_ROWS,
       LAST_ANALYZED
  FROM DBA_IND_STATISTICS
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME';
```

## 变更检查清单

1. 确认在低峰期执行统计信息收集
2. 大表使用合理采样比例（非100%）
3. 收集后验证统计信息已更新
4. 确认优化器选择了更优的执行计划
5. 记录变更前后的执行计划对比
6. 如效果不佳可重新收集或调整method_opt
