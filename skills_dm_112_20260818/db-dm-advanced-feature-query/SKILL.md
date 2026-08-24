---


name: "db-dm-advanced-feature-query"
description: "达梦高级特性查询技能。核心能力：Oracle兼容特性、分区策略（范围/哈希/列表）、物化视图、序列、触发器、PL/SQL块、闪回查询、外部表用法参考。适用场景：查询高级SQL写法示例、确认特性版本兼容性、获取分区/物化视图/序列/触发器用法参考。禁用场景：仅做语法展示与只读查询，不执行任何DDL、不执行DML、不进行角色授权。"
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
# 达梦 高级特性查询

查询达梦数据库高级特性用法，包括Oracle兼容特性、分区策略、物化视图、序列、触发器、PL/SQL块、闪回查询与外部表。

## 核心能力
- Oracle兼容特性查询（兼容模式、类型映射、PL/SQL支持）
- 分区策略参考（范围/哈希/列表/组合分区）
- 物化视图查询与用法参考
- 序列、触发器查询与用法参考
- PL/SQL块语法参考
- 闪回查询（Flashback Query）用法
- 外部表（External Table）用法

## 适用场景
- 查询高级SQL写法示例
- 确认特性版本兼容性
- 获取分区/物化视图/序列/触发器用法参考
- Oracle迁移到达梦的特性兼容确认

## 禁用场景
- 仅做语法展示与只读查询，不执行任何DDL
- 不执行DML、不进行角色授权
- 不创建函数/存储过程
- 不升级版本
- 自包含、单一职责

## 查询Oracle兼容模式

```sql
-- 查询当前兼容模式
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME = 'COMPATIBLE_MODE';
-- 0=不兼容, 1=兼容SQL92, 2=兼容Oracle, 3=兼容MS SQL Server, 4=兼容MySQL

-- 查询Oracle兼容相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('COMPATIBLE_MODE',
                     'ENABLE_MONITOR',
                     'ORACLE_COMPATIBLE',
                     'PLN_DBG',
                     'SVR_LOG');
```

## 分区策略查询

```sql
-- 查询所有分区表
SELECT OWNER,
       TABLE_NAME,
       PARTITIONING_TYPE,
       SUBPARTITIONING_TYPE,
       PARTITION_COUNT
  FROM DBA_PART_TABLES
 ORDER BY OWNER, TABLE_NAME;

-- 查询分区详情
SELECT TABLE_OWNER,
       TABLE_NAME,
       PARTITION_NAME,
       PARTITION_POSITION,
       TABLESPACE_NAME,
       HIGH_VALUE,
       NUM_ROWS
  FROM DBA_TAB_PARTITIONS
 WHERE TABLE_OWNER = UPPER('&schema_name')
   AND TABLE_NAME = UPPER('&table_name')
 ORDER BY PARTITION_POSITION;

-- 分区建表示例（范围分区）
-- CREATE TABLE orders (
--   order_id BIGINT,
--   order_date DATE,
--   amount DECIMAL(10,2)
-- )
-- PARTITION BY RANGE (order_date) (
--   PARTITION p2024 VALUES LESS THAN ('2025-01-01'),
--   PARTITION p2025 VALUES LESS THAN ('2026-01-01'),
--   PARTITION pmax VALUES LESS THAN (MAXVALUE)
-- );

-- 分区建表示例（哈希分区）
-- CREATE TABLE t_hash (id INT, name VARCHAR(100))
-- PARTITION BY HASH (id) PARTITIONS 4;

-- 分区建表示例（列表分区）
-- CREATE TABLE t_list (id INT, region VARCHAR(10))
-- PARTITION BY LIST (region) (
--   PARTITION p_east VALUES ('EAST'),
--   PARTITION p_west VALUES ('WEST'),
--   PARTITION p_default VALUES (DEFAULT)
-- );
```

## 物化视图查询

```sql
-- 查询物化视图
SELECT OWNER,
       MVIEW_NAME,
       QUERY,
       REWRITE_ENABLED,
       REFRESH_MODE,
       REFRESH_METHOD,
       LAST_REFRESH_TYPE,
       LAST_REFRESH_DATE
  FROM DBA_MVIEWS
 WHERE OWNER = UPPER('&schema_name')
 ORDER BY MVIEW_NAME;

-- 物化视图建表示例
-- CREATE MATERIALIZED VIEW mv_order_summary
-- REFRESH COMPLETE ON COMMIT
-- ENABLE QUERY REWRITE
-- AS
--   SELECT region, COUNT(*), SUM(amount)
--     FROM orders GROUP BY region;
```

## 序列查询

```sql
-- 查询序列
SELECT SEQUENCE_OWNER,
       SEQUENCE_NAME,
       MIN_VALUE,
       MAX_VALUE,
       INCREMENT_BY,
       CYCLE_FLAG,
       CACHE_SIZE,
       LAST_NUMBER
  FROM DBA_SEQUENCES
 WHERE SEQUENCE_OWNER = UPPER('&schema_name')
 ORDER BY SEQUENCE_NAME;

-- 序列创建示例
-- CREATE SEQUENCE seq_order_id
--   START WITH 1
--   INCREMENT BY 1
--   NOCACHE
--   NOCYCLE;
```

## 触发器查询

```sql
-- 查询触发器
SELECT OWNER,
       TRIGGER_NAME,
       TRIGGER_TYPE,
       TRIGGERING_EVENT,
       TABLE_NAME,
       STATUS
  FROM DBA_TRIGGERS
 WHERE OWNER = UPPER('&schema_name')
   AND TABLE_NAME = UPPER('&table_name')
 ORDER BY TRIGGER_NAME;

-- 查询触发器源码
SELECT NAME, LINE, TEXT
  FROM DBA_SOURCE
 WHERE OWNER = UPPER('&schema_name')
   AND NAME = UPPER('&trigger_name')
   AND TYPE = 'TRIGGER'
 ORDER BY LINE;
```

## PL/SQL块语法参考

```sql
-- 查询存储过程与函数
SELECT OBJECT_NAME,
       OBJECT_TYPE,
       STATUS,
       CREATED,
       LAST_DDL_TIME
  FROM DBA_OBJECTS
 WHERE OWNER = UPPER('&schema_name')
   AND OBJECT_TYPE IN ('PROCEDURE', 'FUNCTION', 'PACKAGE', 'PACKAGE BODY')
 ORDER BY OBJECT_TYPE, OBJECT_NAME;

-- 查询存储过程源码
SELECT LINE, TEXT
  FROM DBA_SOURCE
 WHERE OWNER = UPPER('&schema_name')
   AND NAME = UPPER('&proc_name')
   AND TYPE = 'PROCEDURE'
 ORDER BY LINE;

-- PL/SQL块示例（匿名块）
-- BEGIN
--   FOR rec IN (SELECT id FROM orders WHERE status = 0) LOOP
--     UPDATE orders SET status = 1 WHERE id = rec.id;
--   END LOOP;
--   COMMIT;
-- END;
```

## 闪回查询

```sql
-- 闪回查询（基于时间戳）
-- SELECT * FROM &schema_name..&table_name
--   AS OF TIMESTAMP TO_DATE('2026-08-01 10:00:00', 'YYYY-MM-DD HH24:MI:SS');

-- 查询UNDO保留时间（闪回窗口）
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME = 'UNDO_RETENTION';

-- 查询事务历史（闪回版本查询）
-- SELECT versions_xid, versions_starttime, versions_endtime, *
--   FROM &schema_name..&table_name
--   VERSIONS BETWEEN TIMESTAMP TO_DATE('2026-08-01 10:00:00', 'YYYY-MM-DD HH24:MI:SS')
--                AND TO_DATE('2026-08-01 12:00:00', 'YYYY-MM-DD HH24:MI:SS');
```

## 外部表查询

```sql
-- 查询外部表
SELECT OWNER,
       TABLE_NAME,
       TYPE_NAME,
       DEFAULT_DIRECTORY_NAME,
       ACCESS_PARAMETERS
  FROM DBA_EXTERNAL_TABLES
 WHERE OWNER = UPPER('&schema_name')
 ORDER BY TABLE_NAME;

-- 外部表创建示例（CSV数据加载）
-- CREATE DIRECTORY ext_dir AS '/data/external';
-- CREATE TABLE ext_orders (
--   order_id INT,
--   order_date VARCHAR(20),
--   amount DECIMAL(10,2)
-- )
-- ORGANIZATION EXTERNAL (
--   TYPE DM_LOADER
--   DEFAULT DIRECTORY ext_dir
--   ACCESS PARAMETERS (
--     RECORDS DELIMITED BY NEWLINE
--     FIELDS TERMINATED BY ','
--   )
--   LOCATION ('orders.csv')
-- );
```

## 特性使用检查清单

1. 确认兼容模式与业务需求匹配
2. 确认分区策略符合数据分布特征
3. 确认物化视图刷新模式与业务时效一致
4. 确认闪回查询在UNDO保留窗口内
5. 确认外部表路径与权限配置正确
