---


name: "db-dm-index-design"
description: "达梦索引设计与创建技能。核心能力：设计联合/覆盖索引、函数索引、反向索引，利用ICP优化，提供INVISIBLE切换与回滚方案。适用场景：为慢查询补齐缺失索引、A/B测试索引、优化联合索引顺序、消除回表。禁用场景：不删除业务关键索引、不在高峰期创建大表索引。"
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
# 达梦 索引设计与创建

为达梦数据库设计并创建合适的索引，支持B-tree、联合索引、函数索引和反向索引，提供INVISIBLE索引A/B测试和回滚方案。

## 核心能力
- 设计联合索引（最左前缀原则）
- 设计覆盖索引消除回表
- 创建函数索引（基于达梦支持的函数）
- 创建反向索引（Reverse Key Index）
- 使用INVISIBLE索引进行A/B测试
- 提供索引创建回滚方案

## 适用场景
- 为慢查询补齐缺失索引
- A/B测试索引效果（INVISIBLE索引）
- 优化联合索引列顺序
- 消除回表（覆盖索引）
- Oracle兼容模式下的索引迁移

## 禁用场景
- 不删除业务关键索引
- 不在高峰期创建大表索引（建议使用ONLINE或维护窗口）
- 不执行分区索引（由分区管理技能负责）
- 大表索引创建建议使用并行或ONLINE模式
- 变更前必须评估写性能影响

## 查询索引现状

```sql
-- 查询表现有索引
SELECT I.INDEX_NAME,
       I.TABLE_NAME,
       I.UNIQUENESS,
       I.INDEX_TYPE,
       I.STATUS,
       I.VISIBILITY,
       C.COLUMN_NAME,
       C.COLUMN_POSITION
  FROM DBA_INDEXES I
  LEFT JOIN DBA_IND_COLUMNS C ON I.INDEX_NAME = C.INDEX_NAME
                             AND I.OWNER = C.INDEX_OWNER
 WHERE I.TABLE_NAME = '&TABLE_NAME'
   AND I.OWNER = '&SCHEMA_NAME'
 ORDER BY I.INDEX_NAME, C.COLUMN_POSITION;

-- 查询索引大小
SELECT S.OWNER,
       S.SEGMENT_NAME AS INDEX_NAME,
       S.TABLESPACE_NAME,
       ROUND(S.BYTES/1024/1024, 2) AS SIZE_MB,
       S.BLOCKS,
       S.EXTENTS
  FROM DBA_SEGMENTS S
 WHERE S.SEGMENT_TYPE = 'INDEX'
   AND S.OWNER = '&SCHEMA_NAME'
 ORDER BY S.BYTES DESC;
```

## 创建B-tree索引

```sql
-- 创建普通B-tree索引
CREATE INDEX IDX_TABLE_COL ON SCHEMA_NAME.TABLE_NAME(COLUMN_NAME)
  TABLESPACE USERS
  STORAGE (INITIAL 32, NEXT 32, ON 32);

-- 创建唯一索引
CREATE UNIQUE INDEX UQ_TABLE_COL ON SCHEMA_NAME.TABLE_NAME(COLUMN_NAME)
  TABLESPACE USERS;

-- 创建在线索引（不阻塞DML，达梦支持）
CREATE INDEX IDX_TABLE_COL ON SCHEMA_NAME.TABLE_NAME(COLUMN_NAME) ONLINE;

-- 回滚方案：
-- DROP INDEX SCHEMA_NAME.IDX_TABLE_COL;
```

## 创建联合索引

```sql
-- 创建联合索引（遵循最左前缀原则）
-- 示例：WHERE col1 = ? AND col2 = ? ORDER BY col3
CREATE INDEX IDX_TABLE_C1_C2_C3
  ON SCHEMA_NAME.TABLE_NAME(COL1, COL2, COL3)
  TABLESPACE USERS;

-- 创建覆盖索引（包含查询所需所有列，消除回表）
-- 注意：达梦支持INCLUDE语法的覆盖索引
CREATE INDEX IDX_TABLE_COVER
  ON SCHEMA_NAME.TABLE_NAME(COL1)
  INCLUDE (COL2, COL3, COL4)
  TABLESPACE USERS;

-- 回滚方案：
-- DROP INDEX SCHEMA_NAME.IDX_TABLE_C1_C2_C3;
-- DROP INDEX SCHEMA_NAME.IDX_TABLE_COVER;
```

## 创建函数索引

```sql
-- 创建函数索引（基于UPPER函数）
CREATE INDEX IDX_TABLE_UPPER_NAME
  ON SCHEMA_NAME.TABLE_NAME(UPPER(COLUMN_NAME))
  TABLESPACE USERS;

-- 创建基于SUBSTR的函数索引
CREATE INDEX IDX_TABLE_SUBSTR_CODE
  ON SCHEMA_NAME.TABLE_NAME(SUBSTR(CODE_COLUMN, 1, 4))
  TABLESPACE USERS;

-- 创建基于CASE表达式的函数索引
CREATE INDEX IDX_TABLE_STATUS_CASE
  ON SCHEMA_NAME.TABLE_NAME(CASE WHEN STATUS = 'ACTIVE' THEN ID ELSE NULL END)
  TABLESPACE USERS;

-- 回滚方案：
-- DROP INDEX SCHEMA_NAME.IDX_TABLE_UPPER_NAME;
-- DROP INDEX SCHEMA_NAME.IDX_TABLE_SUBSTR_CODE;
```

## 创建反向索引

```sql
-- 创建反向索引（Reverse Key Index，适用于递增列减少热点块竞争）
CREATE INDEX IDX_TABLE_REV_ID
  ON SCHEMA_NAME.TABLE_NAME(ID_COLUMN) REVERSE
  TABLESPACE USERS;

-- 反向索引适用于：
-- 1. 单调递增的列（如自增ID）
-- 2. 减少索引热点块竞争
-- 3. 平衡索引树

-- 回滚方案：
-- DROP INDEX SCHEMA_NAME.IDX_TABLE_REV_ID;
```

## INVISIBLE索引（A/B测试）

```sql
-- 创建INVISIBLE索引（不影响现有查询计划，仅用于测试）
CREATE INDEX IDX_TABLE_TEST
  ON SCHEMA_NAME.TABLE_NAME(COLUMN_NAME)
  INVISIBLE
  TABLESPACE USERS;

-- 查询INVISIBLE索引状态
SELECT INDEX_NAME,
       TABLE_NAME,
       VISIBILITY
  FROM DBA_INDEXES
 WHERE VISIBILITY = 'INVISIBLE';

-- 将INVISIBLE索引设为VISIBLE（启用索引）
ALTER INDEX SCHEMA_NAME.IDX_TABLE_TEST VISIBLE;

-- 将索引设为INVISIBLE（禁用但保留）
ALTER INDEX SCHEMA_NAME.IDX_TABLE_TEST INVISIBLE;

-- 回滚方案：
-- DROP INDEX SCHEMA_NAME.IDX_TABLE_TEST;
-- 或恢复为INVISIBLE: ALTER INDEX SCHEMA_NAME.IDX_TABLE_TEST INVISIBLE;
```

## 索引创建最佳实践

```sql
-- 查询缺失索引的表（基于全表扫描检测）
SELECT P.OBJECT_NAME AS TABLE_NAME,
       COUNT(DISTINCT S.SQL_ID) AS FULL_SCAN_SQL_COUNT,
       MAX(P.COST) AS MAX_SCAN_COST
  FROM V$SQL_PLAN P
  JOIN V$SQLSTAT S ON P.HASH_VALUE = S.HASH_VALUE
 WHERE P.OPERATOR_NAME = 'TABLE FULL SCAN'
 GROUP BY P.OBJECT_NAME
 ORDER BY FULL_SCAN_SQL_COUNT DESC
 LIMIT 10;

-- 查询表选择性（基数）
SELECT TABLE_NAME,
       NUM_ROWS,
       BLOCKS,
       LAST_ANALYZED
  FROM DBA_TABLES
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME';

-- 查询列基数（用于评估索引选择性）
SELECT COLUMN_NAME,
       NUM_DISTINCT,
       NUM_NULLS,
       DENSITY
  FROM DBA_TAB_COL_STATISTICS
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME'
 ORDER BY NUM_DISTINCT DESC;
```

## 变更检查清单

1. 变更前评估索引对写性能的影响
2. 确认大表索引使用ONLINE或维护窗口创建
3. 创建INVISIBLE索引进行A/B测试后再启用
4. 保留DROP INDEX回滚语句
5. 创建后验证执行计划是否使用了新索引
6. 确认索引所在表空间有足够空间
