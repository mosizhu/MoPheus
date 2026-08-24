---


name: "db-dm-schema-refactor-design"
description: "达梦表结构重构方案设计技能。核心能力：字段增减、类型变更、在线DDL评估、Oracle兼容性考量、分区重组与表重组方案设计。适用场景：大表字段冗余治理、类型不精准导致存储浪费、在线DDL工具选型咨询、重构可行性评估。禁用场景：仅产出重构方案与DDL草案，不连接数据库执行任何ALTER或在线DDL。"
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
# 达梦 表结构重构方案设计

针对存量表设计重构方案，覆盖字段拆分/合并、类型变更、字段增减、在线DDL评估，评估重构对查询与复制的影响。

## 核心能力
- 字段增减与类型变更方案设计
- 在线DDL可行性评估（ALTER TABLE INPLACE/COPY）
- Oracle兼容性考量（类型映射、语法差异）
- 分区重组与表重组方案设计
- 重构对查询与数据守护复制的影响评估

## 适用场景
- 大表字段冗余治理
- 类型不精准导致存储浪费
- 在线DDL工具选型咨询
- 重构可行性评估

## 禁用场景
- 仅产出重构方案与DDL草案，不连接数据库执行任何ALTER或在线DDL
- 不执行数据订正、不触发实际表重建
- 分库分表迁移方案由迁移专项技能负责
- 自包含、单一职责

## 查询当前表结构与统计

```sql
-- 查询表结构详情
SELECT TABLE_NAME,
       NUM_ROWS,
       BLOCKS,
       EMPTY_BLOCKS,
       AVG_SPACE,
       CHAIN_CNT,
       AVG_ROW_LEN,
       LAST_ANALYZED
  FROM DBA_TABLES
 WHERE OWNER = UPPER('&schema_name')
   AND TABLE_NAME = UPPER('&table_name');

-- 查询字段信息与类型
SELECT COLUMN_NAME,
       DATA_TYPE,
       DATA_LENGTH,
       DATA_PRECISION,
       DATA_SCALE,
       NULLABLE,
       DATA_DEFAULT
  FROM DBA_TAB_COLUMNS
 WHERE OWNER = UPPER('&schema_name')
   AND TABLE_NAME = UPPER('&table_name')
 ORDER BY COLUMN_ID;

-- 查询表分区信息
SELECT TABLE_NAME,
       PARTITIONING_TYPE,
       PARTITION_COUNT,
       STATUS
  FROM DBA_PART_TABLES
 WHERE OWNER = UPPER('&schema_name')
   AND TABLE_NAME = UPPER('&table_name');
```

## 在线DDL可行性评估

```sql
-- 查询表大小评估DDL代价
SELECT SEGMENT_NAME,
       BYTES/1024/1024 AS SIZE_MB
  FROM DBA_SEGMENTS
 WHERE OWNER = UPPER('&schema_name')
   AND SEGMENT_NAME = UPPER('&table_name');

-- 查询表上的依赖对象（索引、约束、触发器）
SELECT 'INDEX' AS OBJ_TYPE, INDEX_NAME AS OBJ_NAME
  FROM DBA_INDEXES WHERE TABLE_OWNER = UPPER('&schema_name') AND TABLE_NAME = UPPER('&table_name')
UNION ALL
SELECT 'CONSTRAINT', CONSTRAINT_NAME
  FROM DBA_CONSTRAINTS WHERE OWNER = UPPER('&schema_name') AND TABLE_NAME = UPPER('&table_name')
UNION ALL
SELECT 'TRIGGER', TRIGGER_NAME
  FROM DBA_TRIGGERS WHERE TABLE_OWNER = UPPER('&schema_name') AND TABLE_NAME = UPPER('&table_name');
```

## 字段变更方案草案

```sql
-- 加列（INSTANT方式，达梦支持快速加列）
ALTER TABLE &schema_name..&table_name ADD (new_col VARCHAR(50) DEFAULT '');

-- 删列（需要锁表，评估影响）
ALTER TABLE &schema_name..&table_name DROP COLUMN old_col;

-- 修改列类型（需评估数据兼容性）
ALTER TABLE &schema_name..&table_name MODIFY (col_name VARCHAR(200));

-- 字段重命名
ALTER TABLE &schema_name..&table_name RENAME COLUMN old_name TO new_name;
```

## Oracle兼容性考量

```sql
-- 查询当前兼容模式
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'COMPATIBLE_MODE';
-- COMPATIBLE_MODE: 0=不兼容, 1=兼容SQL92, 2=兼容Oracle, 3=兼容MS SQL Server, 4=兼容MySQL

-- Oracle兼容模式下类型映射参考:
-- VARCHAR2 -> VARCHAR (达梦原生)
-- NUMBER(p,s) -> DECIMAL(p,s) 或 NUMERIC(p,s)
-- DATE -> DATE (达梦DATE包含时间)
-- CLOB -> TEXT/CLOB
-- BLOB -> BLOB/BINARY

-- 查询是否存在Oracle特有语法依赖
SELECT OBJECT_NAME, OBJECT_TYPE
  FROM DBA_OBJECTS
 WHERE OWNER = UPPER('&schema_name')
   AND OBJECT_TYPE IN ('PROCEDURE', 'FUNCTION', 'PACKAGE', 'TRIGGER')
   AND STATUS = 'INVALID';
```

## 分区重组方案

```sql
-- 查询当前分区布局
SELECT PARTITION_NAME,
       PARTITION_POSITION,
       TABLESPACE_NAME,
       NUM_ROWS,
       HIGH_VALUE
  FROM DBA_TAB_PARTITIONS
 WHERE TABLE_OWNER = UPPER('&schema_name')
   AND TABLE_NAME = UPPER('&table_name')
 ORDER BY PARTITION_POSITION;

-- 分区重组方案（示例：范围分区转间隔分区）
-- 注意: 达梦支持RANGE/HASH/LIST/HASH_RANGE/LIST_RANGE分区
-- 重构步骤草案:
-- 1. 创建新分区表
-- 2. 使用INSERT INTO ... SELECT迁移数据
-- 3. 重命名表切换
-- 4. 重建索引与约束
-- 5. 验证数据一致性
```

## 表重组方案

```sql
-- 检查表碎片与行迁移
SELECT TABLE_NAME,
       NUM_ROWS,
       BLOCKS,
       CHAIN_CNT,
       ROUND(CHAIN_CNT / DECODE(NUM_ROWS, 0, 1, NUM_ROWS) * 100, 2) AS CHAIN_PCT
  FROM DBA_TABLES
 WHERE OWNER = UPPER('&schema_name')
   AND TABLE_NAME = UPPER('&table_name');

-- 表重组方案（在线重定义方式）
-- 步骤草案:
-- 1. 创建临时表（新结构）
-- 2. DBMS_REDEFINITION验证兼容性
-- 3. 全量同步数据
-- 4. 增量同步（同步期间触发器捕获变更）
-- 5. 切换表名完成重组
-- 6. 删除旧表
```

## 重构检查清单

1. 评估表大小与DDL代价
2. 确认非高峰期执行
3. 确认数据守护主备同步延迟可控
4. 备份表数据后再执行结构变更
5. 验证Oracle兼容模式下的语法兼容性
6. 重构后更新统计信息（DBMS_STATS）
