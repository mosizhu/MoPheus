---


name: "db-dm-partition-manage"
description: "达梦分区表管理技能（只读查询）。核心能力：查询分区表结构（范围/哈希/列表分区）、分区使用情况、分区索引状态、分区维护方案评估、分区裁剪效果分析。适用场景：大表分区管理、分区归档策略、分区性能优化。禁用场景：不直接执行分区DDL、不修改分区数据、仅查询与方案评估。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 分区表管理

查询达梦分区表结构、分区使用情况与维护方案，评估分区策略有效性。

## 核心能力
- 分区表结构查询（范围/哈希/列表/组合分区）
- 分区数据分布与使用情况分析
- 分区索引状态检查
- 分区维护方案评估（添加/删除/合并/拆分分区）
- 分区裁剪效果分析
- 分区归档策略评估

## 适用场景
- 大表分区管理
- 分区归档策略制定
- 分区性能优化
- 分区健康度巡检

## 禁用场景
- 不直接执行分区DDL
- 不修改分区数据
- 不删除分区
- 仅查询与方案评估

## 操作模板

```sql
-- ========== 1. 分区表概览 ==========
-- 所有分区表
SELECT OWNER, TABLE_NAME, PARTITIONING_TYPE,
       PARTITION_COUNT, SUBPARTITIONING_TYPE
  FROM DBA_PART_TABLES
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
 ORDER BY PARTITION_COUNT DESC;

-- 分区类型分布
SELECT PARTITIONING_TYPE, COUNT(*) AS CNT
  FROM DBA_PART_TABLES
 GROUP BY PARTITIONING_TYPE;

-- ========== 2. 分区详情查询 ==========
-- 范围分区详情
SELECT TABLE_OWNER, TABLE_NAME, PARTITION_NAME,
       PARTITION_POSITION, HIGH_VALUE, TABLESPACE_NAME,
       NUM_ROWS, BLOCKS
  FROM DBA_PART_RANGE_PARTS
 WHERE TABLE_OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
 ORDER BY TABLE_NAME, PARTITION_POSITION;

-- 哈希分区详情
SELECT TABLE_OWNER, TABLE_NAME, PARTITION_NAME,
       PARTITION_POSITION, TABLESPACE_NAME,
       NUM_ROWS, BLOCKS
  FROM DBA_PART_HASH_PARTS
 WHERE TABLE_OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
 ORDER BY TABLE_NAME;

-- 列表分区详情
SELECT TABLE_OWNER, TABLE_NAME, PARTITION_NAME,
       PARTITION_POSITION, HIGH_VALUE, TABLESPACE_NAME,
       NUM_ROWS
  FROM DBA_PART_LIST_PARTS
 WHERE TABLE_OWNER NOT IN ('SYS','SYSTEM','SYSDBA');

-- ========== 3. 分区数据分布分析 ==========
-- 各分区数据量分布
SELECT TABLE_OWNER, TABLE_NAME, PARTITION_NAME,
       NUM_ROWS, BLOCKS,
       ROUND(BLOCKS*8/1024,2) AS SIZE_MB
  FROM DBA_TAB_PARTITIONS
 WHERE TABLE_OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
 ORDER BY TABLE_NAME, PARTITION_NAME;

-- 分区数据倾斜检测（哈希分区）
SELECT TABLE_NAME,
       MAX(NUM_ROWS) AS MAX_ROWS,
       MIN(NUM_ROWS) AS MIN_ROWS,
       ROUND(AVG(NUM_ROWS),0) AS AVG_ROWS,
       ROUND(MAX(NUM_ROWS)/DECODE(MIN(NUM_ROWS),0,1,MIN(NUM_ROWS)),2) AS SKEW_RATIO
  FROM DBA_TAB_PARTITIONS
 WHERE TABLE_OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
 GROUP BY TABLE_NAME;

-- ========== 4. 分区索引检查 ==========
-- 分区索引状态
SELECT INDEX_OWNER, INDEX_NAME, TABLE_NAME,
       PARTITIONING_TYPE, LOCALITY, ALIGNMENT
  FROM DBA_PART_INDEXES
 WHERE INDEX_OWNER NOT IN ('SYS','SYSTEM','SYSDBA');

-- 分区索引各分区状态
SELECT INDEX_OWNER, INDEX_NAME, PARTITION_NAME,
       STATUS, LEAF_BLOCKS, NUM_ROWS
  FROM DBA_IND_PARTITIONS
 WHERE INDEX_OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
   AND STATUS <> 'USABLE';

-- ========== 5. 分区维护方案评估 ==========
-- 查看最大分区值（范围分区）
SELECT TABLE_NAME, PARTITION_NAME, HIGH_VALUE,
       PARTITION_POSITION
  FROM DBA_PART_RANGE_PARTS
 WHERE PARTITION_POSITION = (
   SELECT MAX(PARTITION_POSITION)
     FROM DBA_PART_RANGE_PARTS b
    WHERE b.TABLE_NAME = DBA_PART_RANGE_PARTS.TABLE_NAME
      AND b.TABLE_OWNER = DBA_PART_RANGE_PARTS.TABLE_OWNER
 );

-- 查看最老分区（适合归档）
SELECT TABLE_OWNER, TABLE_NAME, PARTITION_NAME,
       HIGH_VALUE, NUM_ROWS, LAST_ANALYZED
  FROM DBA_PART_RANGE_PARTS
 WHERE PARTITION_POSITION = 1
   AND TABLE_OWNER NOT IN ('SYS','SYSTEM','SYSDBA');

-- ========== 6. 分区裁剪效果 ==========
-- 分区裁剪检查（需执行计划）
-- EXPLAIN SELECT * FROM &partitioned_table
--   WHERE &partition_key = &value;
-- 检查执行计划中是否出现PARTITION RANGE SINGLE

-- ========== 7. 分区维护方案参考 ==========
-- 添加范围分区:
-- ALTER TABLE &table ADD PARTITION &part_name
--   VALUES LESS THAN (&high_value) TABLESPACE &ts;

-- 删除分区:
-- ALTER TABLE &table DROP PARTITION &part_name;

-- 合并分区:
-- ALTER TABLE &table MERGE PARTITIONS &part1, &part2
--   INTO PARTITION &new_part;

-- 拆分分区:
-- ALTER TABLE &table SPLIT PARTITION &part_name
--   AT (&split_value) INTO (
--     PARTITION &part1 TABLESPACE &ts1,
--     PARTITION &part2 TABLESPACE &ts2
--   );

-- 交换分区:
-- ALTER TABLE &table EXCHANGE PARTITION &part_name
--   WITH TABLE &exchange_table;
```

## 分区管理输出

1. **分区表清单**：所有分区表与分区类型
2. **数据分布分析**：各分区数据量与倾斜检测
3. **索引状态**：不可用分区索引清单
4. **维护方案**：添加/删除/合并/拆分分区建议
5. **归档策略**：适合归档的老分区清单
