---


name: "db-dm-slow-query-find"
description: "达梦慢查询定位与SQL性能查询技能。核心能力：按耗时/逻辑读/执行次数排序TOP SQL、执行计划分析、全表扫描检测、索引使用率统计、sys_stat_statements分析。适用场景：慢查询筛查、执行计划分析、索引评估。禁用场景：不创建索引、不修改SQL语句、不刷新统计信息。"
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
# 达梦 慢查询定位与SQL性能查询

定位达梦数据库中的慢查询SQL，分析执行计划，检测全表扫描，统计索引使用率，为SQL性能优化提供数据支撑。

## 核心能力
- 按耗时、逻辑读、执行次数排序查询TOP SQL
- 分析SQL执行计划（V$SQL_PLAN）
- 检测全表扫描SQL
- 统计索引使用率与未使用索引
- 查询SQL执行统计信息

## 适用场景
- 慢查询TOP N筛查
- 指定SQL的执行计划分析
- 全表扫描检测与索引失效排查
- 索引使用情况评估
- SQL性能基准评估

## 禁用场景
- 仅做查询与参考，不创建索引
- 不修改SQL语句
- 不刷新统计信息（ANALYZE TABLE）
- 不调整慢查询日志开关与阈值
- 自包含、单一职责

## 查询TOP SQL

```sql
-- 按耗时排序的TOP 20 SQL
SELECT SQL_TEXT,
       EXEC_TIME AS TOTAL_ELAPSED_MS,
       N_LOGIC_READS AS LOGICAL_READS,
       N_PHY_READS AS PHYSICAL_READS,
       EXEC_NUM AS EXECUTIONS,
       ROUND(EXEC_TIME / NULLIF(EXEC_NUM, 0), 2) AS AVG_ELAPSED_MS,
       ROUND(N_LOGIC_READS / NULLIF(EXEC_NUM, 0), 2) AS AVG_LOGICAL_READS,
       MEM_USED,
       HASH_VALUE,
       SQL_ID
  FROM V$SQLSTAT
 ORDER BY EXEC_TIME DESC
 LIMIT 20;

-- 按逻辑读排序的TOP 20 SQL
SELECT SQL_TEXT,
       N_LOGIC_READS AS LOGICAL_READS,
       N_PHY_READS AS PHYSICAL_READS,
       EXEC_NUM AS EXECUTIONS,
       EXEC_TIME AS TOTAL_ELAPSED_MS,
       ROUND(N_LOGIC_READS / NULLIF(EXEC_NUM, 0), 2) AS AVG_LOGICAL_READS,
       HASH_VALUE,
       SQL_ID
  FROM V$SQLSTAT
 ORDER BY N_LOGIC_READS DESC
 LIMIT 20;

-- 按执行次数排序的TOP 20 SQL
SELECT SQL_TEXT,
       EXEC_NUM AS EXECUTIONS,
       EXEC_TIME AS TOTAL_ELAPSED_MS,
       N_LOGIC_READS AS LOGICAL_READS,
       ROUND(EXEC_TIME / NULLIF(EXEC_NUM, 0), 2) AS AVG_ELAPSED_MS,
       HASH_VALUE,
       SQL_ID
  FROM V$SQLSTAT
 ORDER BY EXEC_NUM DESC
 LIMIT 20;
```

## 查询SQL执行计划

```sql
-- 通过SQL_ID查询执行计划
SELECT SQL_ID,
       HASH_VALUE,
       PLAN_ID,
       OPERATOR_NAME,
       OBJECT_NAME,
       COST,
       CARDINALITY,
       ROWS,
       CPU_COST,
       IO_COST
  FROM V$SQL_PLAN
 WHERE SQL_ID = '&SQL_ID'
 ORDER BY PLAN_ID;

-- 通过HASH_VALUE查询执行计划
SELECT PLAN_ID,
       OPERATOR_NAME,
       OBJECT_NAME,
       OBJECT_TYPE,
       COST,
       CARDINALITY,
       ROWS,
       ACCESS_PREDICATES,
       FILTER_PREDICATES
  FROM V$SQL_PLAN
 WHERE HASH_VALUE = &HASH_VALUE
 ORDER BY PLAN_ID;
```

## 检测全表扫描

```sql
-- 检测存在全表扫描的SQL
SELECT S.SQL_TEXT,
       S.SQL_ID,
       S.HASH_VALUE,
       P.OPERATOR_NAME,
       P.OBJECT_NAME,
       P.COST,
       P.CARDINALITY
  FROM V$SQLSTAT S
  JOIN V$SQL_PLAN P ON S.HASH_VALUE = P.HASH_VALUE
 WHERE P.OPERATOR_NAME = 'TABLE FULL SCAN'
    OR P.OPERATOR_NAME LIKE '%FULL%TABLE%'
 ORDER BY P.COST DESC;

-- 查询全表扫描次数统计
SELECT P.OBJECT_NAME AS TABLE_NAME,
       COUNT(DISTINCT S.SQL_ID) AS SQL_COUNT,
       SUM(S.EXEC_NUM) AS TOTAL_EXECUTIONS,
       MAX(P.COST) AS MAX_COST
  FROM V$SQL_PLAN P
  JOIN V$SQLSTAT S ON P.HASH_VALUE = S.HASH_VALUE
 WHERE P.OPERATOR_NAME = 'TABLE FULL SCAN'
    OR P.OPERATOR_NAME LIKE '%FULL%TABLE%'
 GROUP BY P.OBJECT_NAME
 ORDER BY MAX_COST DESC;
```

## 查询索引使用情况

```sql
-- 查询索引使用率统计
SELECT I.OWNER,
       I.TABLE_NAME,
       I.INDEX_NAME,
       I.UNIQUENESS,
       S.EXEC_NUM AS INDEX_SCANS,
       S.EXEC_TIME AS INDEX_TIME
  FROM DBA_INDEXES I
  LEFT JOIN V$SQLSTAT S ON S.SQL_TEXT LIKE '%' || I.INDEX_NAME || '%'
 WHERE I.OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
 ORDER BY S.EXEC_NUM DESC NULLS LAST;

-- 查询未使用的索引（基于SQL计划）
SELECT I.OWNER,
       I.TABLE_NAME,
       I.INDEX_NAME,
       I.UNIQUENESS,
       I.STATUS
  FROM DBA_INDEXES I
 WHERE I.OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
   AND I.INDEX_NAME NOT IN (
     SELECT DISTINCT OBJECT_NAME
       FROM V$SQL_PLAN
      WHERE OBJECT_TYPE = 'INDEX')
   AND I.INDEX_TYPE = 'NORMAL'
 ORDER BY I.TABLE_NAME, I.INDEX_NAME;
```

## 查询SQL执行统计

```sql
-- 查询SQL执行统计汇总
SELECT COUNT(*) AS TOTAL_SQL_COUNT,
       SUM(EXEC_NUM) AS TOTAL_EXECUTIONS,
       ROUND(AVG(EXEC_TIME / NULLIF(EXEC_NUM, 0)), 2) AS AVG_ELAPSED_MS,
       ROUND(MAX(EXEC_TIME / NULLIF(EXEC_NUM, 0)), 2) AS MAX_ELAPSED_MS,
       SUM(N_LOGIC_READS) AS TOTAL_LOGICAL_READS,
       SUM(N_PHY_READS) AS TOTAL_PHYSICAL_READS
  FROM V$SQLSTAT;

-- 查询慢SQL详细信息
SELECT SQL_TEXT,
       SQL_ID,
       HASH_VALUE,
       EXEC_NUM,
       EXEC_TIME,
       N_LOGIC_READS,
       N_PHY_READS,
       MEM_USED,
       LAST_EXEC_TIME
  FROM V$SQLSTAT
 WHERE EXEC_TIME / NULLIF(EXEC_NUM, 0) > 1000
 ORDER BY EXEC_TIME DESC;
```

## 运维检查清单

1. 确认无高频全表扫描SQL
2. 确认TOP SQL执行耗时在合理范围
3. 确认未使用索引数量在可控范围
4. 确认逻辑读/物理读比率合理
5. 确认无异常内存使用的SQL
