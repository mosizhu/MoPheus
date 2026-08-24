---


name: "db-dm-complex-query-optimize"
description: "达梦复杂查询优化建议技能。核心能力：分析函数优化、CONNECT BY层次查询优化、分页优化（ROWNUM vs LIMIT）、GROUP BY优化、子查询优化、JOIN优化建议。适用场景：大偏移分页慢查询、多表JOIN性能差、GROUP BY慢、复杂分析SQL优化。禁用场景：不连接数据库执行、不创建索引、不修改数据。"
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
# 达梦 复杂查询优化建议

针对达梦数据库的大分页查询、多表JOIN、GROUP BY聚合、层次查询和子查询等复杂场景，提供优化方案与改写建议。

## 核心能力
- 大偏移分页优化（延迟关联/覆盖索引游标分页）
- JOIN顺序与连接算法建议（Nested Loop/Hash Join/Merge Join）
- GROUP BY与DISTINCT聚合优化
- CONNECT BY层次查询优化
- 子查询优化（IN/EXISTS/标量子查询）
- 分析函数（窗口函数）优化建议

## 适用场景
- LIMIT大偏移慢查询
- 多表JOIN性能差
- GROUP BY/DISTINCT慢
- CONNECT BY层次查询慢
- 复杂分析SQL性能调优

## 禁用场景
- 仅产出优化方案与改写建议
- 不连接数据库执行
- 不创建索引
- 不修改数据
- 不刷新统计信息

## 大偏移分页优化

```sql
-- 问题SQL: 大偏移分页（需要扫描跳过的行）
SELECT ORDER_ID, ORDER_NO, CUST_ID, ORDER_DATE, AMOUNT
  FROM ORDERS
 ORDER BY ORDER_DATE DESC
 LIMIT 100000, 20;

-- 优化方案1: 延迟关联（先通过覆盖索引定位ID，再JOIN取数据）
SELECT O.ORDER_ID, O.ORDER_NO, O.CUST_ID, O.ORDER_DATE, O.AMOUNT
  FROM ORDERS O
  JOIN (SELECT ORDER_ID FROM ORDERS
         ORDER BY ORDER_DATE DESC
         LIMIT 100000, 20) X
    ON O.ORDER_ID = X.ORDER_ID;

-- 优化方案2: 游标分页（基于上一页最后一条记录）
SELECT ORDER_ID, ORDER_NO, CUST_ID, ORDER_DATE, AMOUNT
  FROM ORDERS
 WHERE ORDER_DATE < TO_DATE('2024-01-15 10:30:00', 'YYYY-MM-DD HH24:MI:SS')
 ORDER BY ORDER_DATE DESC
 LIMIT 20;

-- 优化方案3: ROWNUM分页（Oracle兼容模式）
SELECT * FROM (
  SELECT * FROM (
    SELECT ORDER_ID, ORDER_NO, CUST_ID, ORDER_DATE, AMOUNT
      FROM ORDERS
     ORDER BY ORDER_DATE DESC
  ) WHERE ROWNUM <= 100020
) WHERE ROWNUM > 100000;
```

## JOIN优化

```sql
-- 问题SQL: JOIN顺序不合理，小表驱动大表
SELECT /*+ USE_NL(O, D) */ *
  FROM ORDERS O, DEPT D
 WHERE O.DEPT_ID = D.DEPT_ID;

-- 优化建议: 确保小表（DEPT）驱动大表（ORDERS）
-- 使用Hint控制JOIN顺序与算法

-- Nested Loop Join: 适合小表驱动大表，有索引
SELECT /*+ USE_NL(O, D) */
       O.ORDER_ID, O.ORDER_NO, D.DEPT_NAME
  FROM DEPT D
  JOIN ORDERS O ON D.DEPT_ID = O.DEPT_ID
 WHERE D.REGION = 'EAST';

-- Hash Join: 适合大表JOIN大表，无索引
SELECT /*+ USE_HASH(O, D) */
       O.ORDER_ID, D.DEPT_NAME
  FROM ORDERS O
  JOIN DEPT D ON O.DEPT_ID = D.DEPT_ID
 WHERE O.ORDER_DATE >= TO_DATE('2024-01-01', 'YYYY-MM-DD');

-- Merge Join: 适合两表都有排序的JOIN
SELECT /*+ USE_MERGE(O, D) */
       O.ORDER_ID, D.DEPT_NAME
  FROM ORDERS O
  JOIN DEPT D ON O.DEPT_ID = D.DEPT_ID;
```

## GROUP BY优化

```sql
-- 问题SQL: GROUP BY导致临时表与排序
SELECT DEPT_ID, COUNT(*) AS CNT, SUM(AMOUNT) AS TOTAL
  FROM ORDERS
 GROUP BY DEPT_ID
 ORDER BY TOTAL DESC;

-- 优化建议1: 为GROUP BY列创建索引
-- CREATE INDEX IDX_ORDERS_DEPT ON ORDERS(DEPT_ID);

-- 优化建议2: 减少GROUP BY列数
SELECT DEPT_ID, COUNT(*) AS CNT
  FROM ORDERS
 GROUP BY DEPT_ID;

-- 优化建议3: 使用HASH GROUP BY Hint
SELECT /*+ ENABLE_HASH_GBY */
       DEPT_ID, COUNT(*) AS CNT, SUM(AMOUNT) AS TOTAL
  FROM ORDERS
 GROUP BY DEPT_ID;

-- 优化建议4: 分区表利用分区裁剪
SELECT DEPT_ID, COUNT(*) AS CNT
  FROM ORDERS PARTITION(P_202401)
 GROUP BY DEPT_ID;
```

## 子查询优化

```sql
-- 问题SQL: IN子查询可能低效
SELECT * FROM ORDERS
 WHERE CUST_ID IN (SELECT CUST_ID FROM VIP_CUSTOMERS);

-- 优化建议1: 使用EXISTS（半连接）
SELECT O.ORDER_ID, O.ORDER_NO, O.CUST_ID
  FROM ORDERS O
 WHERE EXISTS (
   SELECT 1 FROM VIP_CUSTOMERS V WHERE V.CUST_ID = O.CUST_ID
 );

-- 优化建议2: 使用INNER JOIN
SELECT O.ORDER_ID, O.ORDER_NO, O.CUST_ID
  FROM ORDERS O
  INNER JOIN VIP_CUSTOMERS V ON O.CUST_ID = V.CUST_ID;

-- 问题SQL: 标量子查询在SELECT中（每行执行一次）
SELECT E.EMP_ID, E.EMP_NAME,
       (SELECT D.DEPT_NAME FROM DEPT D WHERE D.DEPT_ID = E.DEPT_ID) AS DEPT_NAME
  FROM EMP E;

-- 优化建议: 使用LEFT JOIN替代标量子查询
SELECT E.EMP_ID, E.EMP_NAME, D.DEPT_NAME
  FROM EMP E
  LEFT JOIN DEPT D ON E.DEPT_ID = D.DEPT_ID;
```

## 分析函数优化

```sql
-- 使用ROW_NUMBER进行分组排名
SELECT ORDER_ID, CUST_ID, ORDER_DATE, AMOUNT
  FROM (
    SELECT ORDER_ID, CUST_ID, ORDER_DATE, AMOUNT,
           ROW_NUMBER() OVER (PARTITION BY CUST_ID ORDER BY ORDER_DATE DESC) AS RN
      FROM ORDERS
  ) WHERE RN <= 5;

-- 使用RANK进行排名
SELECT EMP_ID, DEPT_ID, SALARY,
       RANK() OVER (PARTITION BY DEPT_ID ORDER BY SALARY DESC) AS RANK_NO
  FROM EMP;

-- 使用LAG/LEAD进行行间比较
SELECT ORDER_ID, ORDER_DATE, AMOUNT,
       LAG(AMOUNT, 1) OVER (ORDER BY ORDER_DATE) AS PREV_AMOUNT,
       AMOUNT - LAG(AMOUNT, 1) OVER (ORDER BY ORDER_DATE) AS DIFF
  FROM ORDERS;

-- 使用SUM OVER进行累计求和
SELECT ORDER_ID, ORDER_DATE, AMOUNT,
       SUM(AMOUNT) OVER (ORDER BY ORDER_DATE
                         ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS CUMULATIVE
  FROM ORDERS;
```

## CONNECT BY层次查询优化

```sql
-- 查询组织层级结构
SELECT EMP_ID, EMP_NAME, MANAGER_ID,
       LEVEL AS ORG_LEVEL,
       SYS_CONNECT_BY_PATH(EMP_NAME, '/') AS PATH
  FROM EMP
 START WITH MANAGER_ID IS NULL
 CONNECT BY PRIOR EMP_ID = MANAGER_ID
 ORDER SIBLINGS BY EMP_NAME;

-- 优化建议1: 为CONNECT BY列创建索引
-- CREATE INDEX IDX_EMP_MANAGER ON EMP(MANAGER_ID);
-- CREATE INDEX IDX_EMP_ID ON EMP(EMP_ID);

-- 优化建议2: 限制层次深度
SELECT EMP_ID, EMP_NAME, MANAGER_ID,
       LEVEL AS ORG_LEVEL
  FROM EMP
 START WITH MANAGER_ID IS NULL
 CONNECT BY PRIOR EMP_ID = MANAGER_ID
   AND LEVEL <= 3;

-- 优化建议3: 使用递归CTE替代（达梦支持WITH RECURSIVE）
WITH RECURSIVE ORG_TREE AS (
  SELECT EMP_ID, EMP_NAME, MANAGER_ID, 1 AS ORG_LEVEL
    FROM EMP
   WHERE MANAGER_ID IS NULL
  UNION ALL
  SELECT E.EMP_ID, E.EMP_NAME, E.MANAGER_ID, T.ORG_LEVEL + 1
    FROM EMP E
   JOIN ORG_TREE T ON E.MANAGER_ID = T.EMP_ID
)
SELECT * FROM ORG_TREE WHERE ORG_LEVEL <= 3;
```

## 优化检查清单

1. 大分页查询是否使用延迟关联或游标分页
2. JOIN是否选择了正确的连接算法
3. GROUP BY列是否有索引
4. 子查询是否可优化为JOIN
5. 标量子查询是否可替换为JOIN
6. 层次查询是否限制了深度
7. 分析函数是否合理使用
8. 是否考虑达梦优化器Hint
