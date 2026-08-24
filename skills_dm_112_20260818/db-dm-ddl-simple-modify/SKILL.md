---


name: "db-dm-ddl-simple-modify"
description: "达梦表结构轻量变更评估技能。核心能力：DDL风险评估查询、分区管理查询、索引创建方案评估、VACUUM/ANALYZE方案评估、表膨胀检测。适用场景：评估DDL风险、查询分区适用性、索引添加方案评估、表膨胀检测。禁用场景：不直接执行大表DDL、不执行DROP TABLE/DROP DATABASE。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦数据库实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦 表结构轻量变更评估

评估达梦数据库表结构变更的风险，包括DDL风险评估、分区管理评估、索引创建方案和表膨胀检测，为安全变更提供方案建议。

## 核心能力
- DDL风险评估与影响范围分析
- 分区表管理评估（添加/拆分/合并分区）
- 索引创建方案评估（ONLINE模式选择）
- 表膨胀检测与VACUUM评估
- 统计信息评估

## 适用场景
- 评估DDL操作风险
- 查询分区适用性
- 索引添加方案评估
- 表膨胀检测与治理
- 表重建方案评估

## 禁用场景
- 不直接执行大表DDL
- 不执行DROP TABLE/DROP DATABASE
- 不执行TRUNCATE
- 仅提供评估与建议方案
- 大表DDL建议使用ONLINE或维护窗口

## DDL风险评估

```sql
-- 查询表大小与行数（评估DDL影响）
SELECT S.OWNER,
       S.SEGMENT_NAME AS TABLE_NAME,
       ROUND(S.BYTES/1024/1024, 2) AS SIZE_MB,
       S.BLOCKS,
       S.EXTENTS,
       T.NUM_ROWS,
       T.LAST_ANALYZED,
       T.PARTITIONED
  FROM DBA_SEGMENTS S
  LEFT JOIN DBA_TABLES T ON S.OWNER = T.OWNER AND S.SEGMENT_NAME = T.TABLE_NAME
 WHERE S.SEGMENT_TYPE = 'TABLE'
   AND S.OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
   AND S.SEGMENT_NAME = '&TABLE_NAME'
 ORDER BY S.BYTES DESC;

-- 查询表的依赖对象（评估级联影响）
SELECT REFERENCED_NAME AS TABLE_NAME,
       REFERENCED_TYPE,
       NAME AS DEPENDENT_NAME,
       TYPE AS DEPENDENT_TYPE
  FROM DBA_DEPENDENCIES
 WHERE REFERENCED_NAME = '&TABLE_NAME'
   AND REFERENCED_OWNER = '&SCHEMA_NAME'
 ORDER BY TYPE, NAME;

-- 查询表的约束信息
SELECT C.CONSTRAINT_NAME,
       C.CONSTRAINT_TYPE,
       C.STATUS,
       C.SEARCH_CONDITION,
       CC.COLUMN_NAME
  FROM DBA_CONSTRAINTS C
  LEFT JOIN DBA_CONS_COLUMNS CC ON C.OWNER = CC.OWNER
                                AND C.CONSTRAINT_NAME = CC.CONSTRAINT_NAME
 WHERE C.TABLE_NAME = '&TABLE_NAME'
   AND C.OWNER = '&SCHEMA_NAME'
 ORDER BY C.CONSTRAINT_TYPE, CC.POSITION;
```

## 分区管理评估

```sql
-- 查询分区表信息
SELECT TABLE_OWNER,
       TABLE_NAME,
       PARTITIONING_TYPE,
       PARTITION_COUNT,
       PARTITIONING_KEY_COUNT
  FROM DBA_PART_TABLES
 WHERE TABLE_OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME';

-- 查询分区详细信息
SELECT TABLE_OWNER,
       TABLE_NAME,
       PARTITION_NAME,
       PARTITION_POSITION,
       TABLESPACE_NAME,
       HIGH_VALUE,
       NUM_ROWS,
       BLOCKS
  FROM DBA_TAB_PARTITIONS
 WHERE TABLE_OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME'
 ORDER BY PARTITION_POSITION;

-- 评估分区添加方案（范围分区）
-- 建议：为时间序列表添加新分区
-- ALTER TABLE SCHEMA_NAME.TABLE_NAME
--   ADD PARTITION P_202402 VALUES LESS THAN
--   (TO_DATE('2024-03-01', 'YYYY-MM-DD'));

-- 评估分区拆分方案
-- 建议：将大分区拆分为小分区
-- ALTER TABLE SCHEMA_NAME.TABLE_NAME
--   SPLIT PARTITION P_202401 AT (TO_DATE('2024-01-16', 'YYYY-MM-DD'))
--   INTO (PARTITION P_202401A, PARTITION P_202401B);
```

## 索引创建方案评估

```sql
-- 查询表现有索引
SELECT I.INDEX_NAME,
       I.TABLE_NAME,
       I.UNIQUENESS,
       I.INDEX_TYPE,
       I.STATUS,
       I.LAST_ANALYZED
  FROM DBA_INDEXES I
 WHERE I.TABLE_NAME = '&TABLE_NAME'
   AND I.OWNER = '&SCHEMA_NAME'
 ORDER BY I.INDEX_NAME;

-- 查询索引列
SELECT INDEX_NAME,
       COLUMN_NAME,
       COLUMN_POSITION,
       DESCEND
  FROM DBA_IND_COLUMNS
 WHERE TABLE_OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME'
 ORDER BY INDEX_NAME, COLUMN_POSITION;

-- 评估索引创建空间需求
SELECT S.SEGMENT_NAME AS TABLE_NAME,
       ROUND(S.BYTES/1024/1024, 2) AS TABLE_SIZE_MB,
       S.BLOCKS
  FROM DBA_SEGMENTS S
 WHERE S.OWNER = '&SCHEMA_NAME'
   AND S.SEGMENT_NAME = '&TABLE_NAME'
   AND S.SEGMENT_TYPE = 'TABLE';

-- 建议索引创建方案（评估后输出）
-- 方案1: 小表直接创建
-- CREATE INDEX IDX_COL ON SCHEMA_NAME.TABLE_NAME(COLUMN_NAME) ONLINE;

-- 方案2: 大表使用ONLINE模式
-- CREATE INDEX IDX_COL ON SCHEMA_NAME.TABLE_NAME(COLUMN_NAME) ONLINE
--   TABLESPACE USERS
--   PARALLEL 4;
-- ALTER INDEX IDX_COL NOPARALLEL;
```

## 表膨胀检测

```sql
-- 查询表段信息（评估膨胀）
SELECT S.OWNER,
       S.SEGMENT_NAME AS TABLE_NAME,
       ROUND(S.BYTES/1024/1024, 2) AS SEGMENT_SIZE_MB,
       S.BLOCKS,
       S.EXTENTS,
       T.NUM_ROWS,
       T.BLOCKS AS TABLE_BLOCKS,
       T.EMPTY_BLOCKS,
       T.AVG_SPACE
  FROM DBA_SEGMENTS S
  LEFT JOIN DBA_TABLES T ON S.OWNER = T.OWNER AND S.SEGMENT_NAME = T.TABLE_NAME
 WHERE S.SEGMENT_TYPE = 'TABLE'
   AND S.OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
 ORDER BY S.BYTES DESC
 LIMIT 20;

-- 评估表膨胀率
SELECT T.OWNER,
       T.TABLE_NAME,
       T.NUM_ROWS,
       T.BLOCKS,
       T.EMPTY_BLOCKS,
       T.AVG_SPACE,
       T.LAST_ANALYZED,
       ROUND((T.EMPTY_BLOCKS + T.AVG_SPACE / 8) * 100.0 /
             NULLIF(T.BLOCKS, 0), 2) AS FRAGMENT_RATIO_PCT
  FROM DBA_TABLES T
 WHERE T.OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
   AND T.BLOCKS > 0
 ORDER BY FRAGMENT_RATIO_PCT DESC
 LIMIT 20;

-- 评估VACUUM需求
-- 建议：当FRAGMENT_RATIO_PCT > 20%时考虑VACUUM
-- 方案: CALL SP_ANALYZE_TABLE('SCHEMA_NAME.TABLE_NAME', 100, TRUE);
```

## 小表INSTANT DDL评估

```sql
-- 查询表是否支持INSTANT DDL（小表快速变更）
SELECT T.OWNER,
       T.TABLE_NAME,
       T.NUM_ROWS,
       T.BLOCKS,
       ROUND(S.BYTES/1024/1024, 2) AS SIZE_MB
  FROM DBA_TABLES T
  LEFT JOIN DBA_SEGMENTS S ON T.OWNER = S.OWNER AND T.TABLE_NAME = S.SEGMENT_NAME
 WHERE T.TABLE_NAME = '&TABLE_NAME'
   AND T.OWNER = '&SCHEMA_NAME';

-- 评估结论与建议方案
-- 小表（<10MB）可直接执行ALTER TABLE ADD COLUMN:
-- ALTER TABLE SCHEMA_NAME.TABLE_NAME ADD COLUMN NEW_COL VARCHAR(100) DEFAULT 'N';

-- 大表建议方案:
-- 1. 使用ONLINE方式添加列（如达梦支持）
-- 2. 在维护窗口执行
-- 3. 分批处理数据迁移
```

## 变更评估检查清单

1. 确认表大小与行数（评估变更时间）
2. 确认无活跃长事务锁定目标表
3. 确认分区方案是否需要调整
4. 确认索引创建空间是否充足
5. 确认大表DDL使用ONLINE或维护窗口
6. 确认表膨胀率是否需要VACUUM
7. 确认依赖对象是否受影响
