---


name: "db-dm-data-dictionary-gen"
description: "达梦数据字典自动生成与评审技能。核心能力：基于DBA_TAB_COLUMNS/DBA_CONSTRAINTS/DBA_INDEXES/DBA_CONS_COLUMNS等元数据，自动生成或评审指定库/表的数据字典，涵盖字段含义、数据类型、约束、默认值、索引与主外键关系，并标注潜在问题。适用场景：接手存量库梳理字段含义、编写数据字典文档、上线前元数据评审。禁用场景：不执行写操作、不修改表结构、不导出业务数据行。"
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
# 达梦 数据字典自动生成

基于达梦数据库元数据视图自动生成或评审数据字典，涵盖字段含义、数据类型、约束、默认值、索引和主外键关系。

## 核心能力
- 查询表结构信息（列名、类型、是否可空、默认值）
- 查询约束信息（主键、外键、唯一约束、CHECK约束）
- 查询索引信息（索引名、索引列、索引类型）
- 查询注释信息（表注释、列注释）
- 标注潜在问题（无主键表、无注释字段等）
- 生成结构化数据字典

## 适用场景
- 接手存量库梳理字段含义
- 编写数据字典文档
- 上线前元数据评审
- 异构数据库同步字段核对
- 合规检查数据元数据

## 禁用场景
- 仅读取元数据并产出字典文档
- 不执行任何写操作
- 不修改表结构
- 不导出业务数据行
- 自包含、单一职责

## 查询表结构信息

```sql
-- 查询指定表的所有列信息
SELECT T.TABLE_NAME,
       C.COLUMN_NAME,
       C.DATA_TYPE,
       C.DATA_LENGTH,
       C.DATA_PRECISION,
       C.DATA_SCALE,
       C.NULLABLE,
       C.DATA_DEFAULT,
       C.COLUMN_ID,
       CC.COMMENTS
  FROM DBA_TABLES T
  JOIN DBA_TAB_COLUMNS C ON T.OWNER = C.OWNER AND T.TABLE_NAME = C.TABLE_NAME
  LEFT JOIN DBA_COL_COMMENTS CC ON C.OWNER = CC.OWNER
                               AND C.TABLE_NAME = CC.TABLE_NAME
                               AND C.COLUMN_NAME = CC.COLUMN_NAME
 WHERE T.OWNER = '&SCHEMA_NAME'
   AND T.TABLE_NAME = '&TABLE_NAME'
 ORDER BY C.COLUMN_ID;
```

## 查询约束信息

```sql
-- 查询表的主键约束
SELECT C.CONSTRAINT_NAME,
       C.CONSTRAINT_TYPE,
       CC.COLUMN_NAME,
       CC.POSITION
  FROM DBA_CONSTRAINTS C
  JOIN DBA_CONS_COLUMNS CC ON C.OWNER = CC.OWNER
                           AND C.CONSTRAINT_NAME = CC.CONSTRAINT_NAME
 WHERE C.OWNER = '&SCHEMA_NAME'
   AND C.TABLE_NAME = '&TABLE_NAME'
   AND C.CONSTRAINT_TYPE = 'P'
 ORDER BY CC.POSITION;

-- 查询表的外键约束
SELECT C.CONSTRAINT_NAME,
       CC.COLUMN_NAME,
       R.TABLE_NAME AS REF_TABLE,
       RCC.COLUMN_NAME AS REF_COLUMN
  FROM DBA_CONSTRAINTS C
  JOIN DBA_CONS_COLUMNS CC ON C.OWNER = CC.OWNER
                           AND C.CONSTRAINT_NAME = CC.CONSTRAINT_NAME
  JOIN DBA_CONSTRAINTS R ON C.R_OWNER = R.OWNER
                        AND C.R_CONSTRAINT_NAME = R.CONSTRAINT_NAME
  JOIN DBA_CONS_COLUMNS RCC ON R.OWNER = RCC.OWNER
                           AND R.CONSTRAINT_NAME = RCC.CONSTRAINT_NAME
 WHERE C.OWNER = '&SCHEMA_NAME'
   AND C.TABLE_NAME = '&TABLE_NAME'
   AND C.CONSTRAINT_TYPE = 'R'
 ORDER BY C.CONSTRAINT_NAME, CC.POSITION;

-- 查询表的CHECK约束
SELECT C.CONSTRAINT_NAME,
       C.SEARCH_CONDITION
  FROM DBA_CONSTRAINTS C
 WHERE C.OWNER = '&SCHEMA_NAME'
   AND C.TABLE_NAME = '&TABLE_NAME'
   AND C.CONSTRAINT_TYPE = 'C';

-- 查询表的唯一约束
SELECT C.CONSTRAINT_NAME,
       CC.COLUMN_NAME,
       CC.POSITION
  FROM DBA_CONSTRAINTS C
  JOIN DBA_CONS_COLUMNS CC ON C.OWNER = CC.OWNER
                           AND C.CONSTRAINT_NAME = CC.CONSTRAINT_NAME
 WHERE C.OWNER = '&SCHEMA_NAME'
   AND C.TABLE_NAME = '&TABLE_NAME'
   AND C.CONSTRAINT_TYPE = 'U'
 ORDER BY C.CONSTRAINT_NAME, CC.POSITION;
```

## 查询索引信息

```sql
-- 查询表的索引信息
SELECT I.INDEX_NAME,
       I.UNIQUENESS,
       I.INDEX_TYPE,
       I.STATUS,
       IC.COLUMN_NAME,
       IC.COLUMN_POSITION,
       IC.DESCEND
  FROM DBA_INDEXES I
  JOIN DBA_IND_COLUMNS IC ON I.OWNER = IC.INDEX_OWNER
                         AND I.INDEX_NAME = IC.INDEX_NAME
 WHERE I.OWNER = '&SCHEMA_NAME'
   AND I.TABLE_NAME = '&TABLE_NAME'
 ORDER BY I.INDEX_NAME, IC.COLUMN_POSITION;

-- 查询索引统计信息
SELECT I.INDEX_NAME,
       I.BLEVEL,
       I.LEAF_BLOCKS,
       I.DISTINCT_KEYS,
       I.CLUSTERING_FACTOR,
       I.NUM_ROWS,
       I.LAST_ANALYZED
  FROM DBA_IND_STATISTICS I
 WHERE I.OWNER = '&SCHEMA_NAME'
   AND I.TABLE_NAME = '&TABLE_NAME';
```

## 查询表注释

```sql
-- 查询表注释
SELECT TABLE_NAME,
       COMMENTS
  FROM DBA_TAB_COMMENTS
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME';

-- 查询所有列注释
SELECT COLUMN_NAME,
       COMMENTS
  FROM DBA_COL_COMMENTS
 WHERE OWNER = '&SCHEMA_NAME'
   AND TABLE_NAME = '&TABLE_NAME'
 ORDER BY COLUMN_NAME;
```

## 查询Schema下所有表概览

```sql
-- 查询Schema下所有表及其行数
SELECT T.TABLE_NAME,
       TC.COMMENTS AS TABLE_COMMENT,
       T.NUM_ROWS,
       T.LAST_ANALYZED,
       T.TABLESPACE_NAME
  FROM DBA_TABLES T
  LEFT JOIN DBA_TAB_COMMENTS TC ON T.OWNER = TC.OWNER
                                AND T.TABLE_NAME = TC.TABLE_NAME
 WHERE T.OWNER = '&SCHEMA_NAME'
 ORDER BY T.TABLE_NAME;

-- 查询无注释的表
SELECT T.TABLE_NAME
  FROM DBA_TABLES T
  LEFT JOIN DBA_TAB_COMMENTS TC ON T.OWNER = TC.OWNER
                                AND T.TABLE_NAME = TC.TABLE_NAME
 WHERE T.OWNER = '&SCHEMA_NAME'
   AND (TC.COMMENTS IS NULL OR TC.COMMENTS = '')
   AND T.TABLE_NAME NOT LIKE 'BIN$%'
 ORDER BY T.TABLE_NAME;
```

## 标注潜在问题

```sql
-- 查询无主键的表
SELECT T.OWNER,
       T.TABLE_NAME
  FROM DBA_TABLES T
 WHERE T.OWNER = '&SCHEMA_NAME'
   AND T.TABLE_NAME NOT IN (
     SELECT TABLE_NAME
       FROM DBA_CONSTRAINTS
      WHERE OWNER = T.OWNER
        AND CONSTRAINT_TYPE = 'P'
   )
   AND T.TABLE_NAME NOT LIKE 'BIN$%'
 ORDER BY T.TABLE_NAME;

-- 查询无注释的列
SELECT T.TABLE_NAME,
       C.COLUMN_NAME,
       C.DATA_TYPE
  FROM DBA_TABLES T
  JOIN DBA_TAB_COLUMNS C ON T.OWNER = C.OWNER AND T.TABLE_NAME = C.TABLE_NAME
  LEFT JOIN DBA_COL_COMMENTS CC ON C.OWNER = CC.OWNER
                                AND C.TABLE_NAME = CC.TABLE_NAME
                                AND C.COLUMN_NAME = CC.COLUMN_NAME
 WHERE T.OWNER = '&SCHEMA_NAME'
   AND (CC.COMMENTS IS NULL OR CC.COMMENTS = '')
   AND T.TABLE_NAME NOT LIKE 'BIN$%'
 ORDER BY T.TABLE_NAME, C.COLUMN_ID;

-- 查询无索引的外键列
SELECT C.TABLE_NAME,
       CC.COLUMN_NAME,
       C.CONSTRAINT_NAME AS FK_NAME
  FROM DBA_CONSTRAINTS C
  JOIN DBA_CONS_COLUMNS CC ON C.OWNER = CC.OWNER
                           AND C.CONSTRAINT_NAME = CC.CONSTRAINT_NAME
 WHERE C.OWNER = '&SCHEMA_NAME'
   AND C.CONSTRAINT_TYPE = 'R'
   AND NOT EXISTS (
     SELECT 1
       FROM DBA_IND_COLUMNS IC
      WHERE IC.TABLE_OWNER = C.OWNER
        AND IC.TABLE_NAME = C.TABLE_NAME
        AND IC.COLUMN_NAME = CC.COLUMN_NAME
   )
 ORDER BY C.TABLE_NAME, C.CONSTRAINT_NAME;

-- 查询允许NULL的列（可能需要NOT NULL约束）
SELECT T.TABLE_NAME,
       C.COLUMN_NAME,
       C.DATA_TYPE,
       C.NULLABLE
  FROM DBA_TABLES T
  JOIN DBA_TAB_COLUMNS C ON T.OWNER = C.OWNER AND T.TABLE_NAME = C.TABLE_NAME
 WHERE T.OWNER = '&SCHEMA_NAME'
   AND C.NULLABLE = 'Y'
   AND C.COLUMN_NAME NOT IN (
     'CREATE_TIME', 'UPDATE_TIME', 'CREATE_BY', 'UPDATE_BY',
     'REMARK', 'DESCRIPTION', 'MEMO', 'EXT_DATA'
   )
   AND T.TABLE_NAME NOT LIKE 'BIN$%'
 ORDER BY T.TABLE_NAME, C.COLUMN_ID;
```

## 生成数据字典模板

```text
数据字典 - 表名: &TABLE_NAME
====================================================

表注释: <从DBA_TAB_COMMENTS获取>

| 列名 | 数据类型 | 长度/精度 | 可空 | 默认值 | 注释 |
|------|----------|-----------|------|--------|------|
| ID   | BIGINT   | 8         | N    | -      | 主键ID |
| NAME | VARCHAR  | 100       | N    | -      | 名称 |

主键: PK_TABLE_NAME (ID)
外键: FK_TABLE_REF (REF_ID) -> REF_TABLE(ID)
唯一约束: UQ_TABLE_CODE (CODE)
CHECK约束: CHK_TABLE_STATUS (STATUS IN ('01','02','03'))

索引:
  IDX_TABLE_NAME (NAME)
  IDX_TABLE_STATUS_DATE (STATUS, CREATE_DATE)

潜在问题:
  - 列NAME无注释
  - 外键REF_ID无索引
```

## 数据字典检查清单

1. 所有表是否有注释
2. 所有列是否有注释
3. 所有表是否有主键
4. 外键列是否有索引
5. 关键字段是否有NOT NULL约束
6. 约束是否完整（CHECK/UNIQUE）
7. 索引是否覆盖高频查询列
8. 数据类型是否合理
