---


name: "db-dm-sql-rewrite"
description: "达梦SQL审查与重写技能。核心能力：检查SELECT *、隐式类型转换、LIKE前导%、列上函数、缺失WHERE、ROWNUM误用等SQL规范问题，生成优化后的SQL文本。适用场景：开发提交SQL前的合规审查、性能敏感SQL的等价重写建议、索引友好改写。禁用场景：不连接数据库执行、不创建/删除索引、不修改数据。"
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
# 达梦 SQL审查与重写

对达梦数据库的SQL语句进行规范检查和性能重写，生成优化后的SQL文本，考虑达梦Oracle兼容模式特性。

## 核心能力
- 检查SQL规范问题（SELECT *、缺失WHERE等）
- 检查隐式类型转换
- 检查LIKE前导%模糊匹配
- 检查列上函数导致索引失效
- 检查ROWNUM误用与分页优化
- 生成优化后的等价SQL文本

## 适用场景
- 开发提交SQL前的合规审查
- 性能敏感SQL的等价重写建议
- 索引友好改写
- Oracle兼容模式下的SQL适配

## 禁用场景
- 不连接数据库执行SQL
- 不创建/删除索引
- 不修改数据
- 不刷新统计信息
- 仅产出改写后的SQL文本与建议

## 审查规则

### 规则1: 禁止SELECT *

```sql
-- 问题SQL: 使用SELECT * 查询所有列
SELECT * FROM EMP WHERE DEPT_ID = 10;

-- 优化SQL: 明确列出需要的列
SELECT EMP_ID, EMP_NAME, DEPT_ID, HIRE_DATE
  FROM EMP
 WHERE DEPT_ID = 10;
```

### 规则2: 避免隐式类型转换

```sql
-- 问题SQL: 字符串列与数字比较（隐式转换导致索引失效）
SELECT * FROM ORDERS WHERE ORDER_NO = 20240101;

-- 优化SQL: 使用正确的类型比较
SELECT ORDER_ID, ORDER_NO, ORDER_DATE, AMOUNT
  FROM ORDERS
 WHERE ORDER_NO = '20240101';

-- 问题SQL: 日期列与字符串比较
SELECT * FROM ORDERS WHERE ORDER_DATE = '2024-01-01';

-- 优化SQL: 使用DATE函数显式转换
SELECT ORDER_ID, ORDER_NO, ORDER_DATE, AMOUNT
  FROM ORDERS
 WHERE ORDER_DATE = TO_DATE('2024-01-01', 'YYYY-MM-DD');
```

### 规则3: 避免LIKE前导%模糊匹配

```sql
-- 问题SQL: LIKE前导%导致无法使用索引
SELECT * FROM CUSTOMERS WHERE CUST_NAME LIKE '%张%';

-- 优化SQL: 使用后缀匹配（可使用索引）
SELECT CUST_ID, CUST_NAME, PHONE
  FROM CUSTOMERS
 WHERE CUST_NAME LIKE '张%';

-- 优化SQL: 达梦支持全文索引（如数据量大）
-- CREATE CONTEXT INDEX IDX_CUST_NAME ON CUSTOMERS(CUST_NAME);
-- SELECT CUST_ID, CUST_NAME FROM CUSTOMERS
--  WHERE CONTAINS(CUST_NAME, '张') > 0;
```

### 规则4: 避免在索引列上使用函数

```sql
-- 问题SQL: 函数包裹索引列导致索引失效
SELECT * FROM ORDERS
 WHERE TO_CHAR(ORDER_DATE, 'YYYY-MM-DD') = '2024-01-01';

-- 优化SQL: 使用范围查询（可使用索引）
SELECT ORDER_ID, ORDER_NO, ORDER_DATE, AMOUNT
  FROM ORDERS
 WHERE ORDER_DATE >= TO_DATE('2024-01-01', 'YYYY-MM-DD')
   AND ORDER_DATE < TO_DATE('2024-01-02', 'YYYY-MM-DD');

-- 问题SQL: UPPER函数导致索引失效
SELECT * FROM EMP WHERE UPPER(EMP_NAME) = 'ZHANG SAN';

-- 优化SQL: 创建函数索引后直接查询
-- CREATE INDEX IDX_EMP_UPPER_NAME ON EMP(UPPER(EMP_NAME));
SELECT EMP_ID, EMP_NAME, DEPT_ID
  FROM EMP
 WHERE UPPER(EMP_NAME) = 'ZHANG SAN';

-- 优化SQL: 或在应用层统一大小写
SELECT EMP_ID, EMP_NAME, DEPT_ID
  FROM EMP
 WHERE EMP_NAME = 'Zhang San';
```

### 规则5: 检查缺失WHERE子句

```sql
-- 问题SQL: 无WHERE条件的全表查询
SELECT COUNT(*) FROM BIG_TABLE;

-- 优化SQL: 添加必要的WHERE条件
SELECT COUNT(*) FROM BIG_TABLE
 WHERE CREATE_DATE >= TO_DATE('2024-01-01', 'YYYY-MM-DD');

-- 问题SQL: UPDATE无WHERE条件（高危）
-- UPDATE EMP SET SALARY = SALARY * 1.1;  -- 禁止！全表更新

-- 优化SQL: 添加WHERE条件
UPDATE EMP SET SALARY = SALARY * 1.1
 WHERE DEPT_ID = 10
   AND STATUS = 'ACTIVE';
```

### 规则6: ROWNUM分页优化

```sql
-- 问题SQL: ROWNUM直接分页（可能全表扫描后取数据）
SELECT * FROM (
  SELECT ROWNUM AS RN, T.*
    FROM BIG_TABLE T
   WHERE ROWNUM <= 20
) WHERE RN > 0;

-- 优化SQL: 达梦支持LIMIT语法（推荐）
SELECT COL1, COL2, COL3
  FROM BIG_TABLE
 LIMIT 0, 20;

-- 优化SQL: 带条件分页
SELECT COL1, COL2, COL3
  FROM BIG_TABLE
 WHERE STATUS = 'ACTIVE'
 ORDER BY CREATE_DATE DESC
 LIMIT 0, 20;

-- 优化SQL: 大偏移量分页使用延迟关联
SELECT T.COL1, T.COL2, T.COL3
  FROM BIG_TABLE T
  JOIN (SELECT ID FROM BIG_TABLE
         WHERE STATUS = 'ACTIVE'
         ORDER BY CREATE_DATE DESC
         LIMIT 10000, 20) X
    ON T.ID = X.ID;
```

### 规则7: 避免NOT IN与NULL值问题

```sql
-- 问题SQL: NOT IN可能因NULL值导致结果错误
SELECT * FROM ORDERS
 WHERE CUST_ID NOT IN (SELECT CUST_ID FROM BLACKLIST);

-- 优化SQL: 使用NOT EXISTS
SELECT ORDER_ID, ORDER_NO, CUST_ID, AMOUNT
  FROM ORDERS O
 WHERE NOT EXISTS (
   SELECT 1 FROM BLACKLIST B WHERE B.CUST_ID = O.CUST_ID
 );

-- 优化SQL: 或使用LEFT JOIN + IS NULL
SELECT O.ORDER_ID, O.ORDER_NO, O.CUST_ID, O.AMOUNT
  FROM ORDERS O
  LEFT JOIN BLACKLIST B ON O.CUST_ID = B.CUST_ID
 WHERE B.CUST_ID IS NULL;
```

### 规则8: 达梦Oracle兼容模式注意事项

```sql
-- 达梦兼容Oracle模式下的SQL适配
-- 注意：达梦兼容模式下使用Oracle语法，兼容MySQL模式下使用MySQL语法

-- Oracle兼容模式: 使用ROWNUM
SELECT EMP_ID, EMP_NAME FROM EMP WHERE ROWNUM <= 10;

-- MySQL兼容模式: 使用LIMIT
SELECT EMP_ID, EMP_NAME FROM EMP LIMIT 10;

-- 达梦支持NVL（Oracle兼容模式）
SELECT EMP_ID, NVL(DEPT_ID, 0) AS DEPT_ID FROM EMP;

-- 达梦支持DECODE（Oracle兼容模式）
SELECT EMP_ID,
       DECODE(STATUS, 'A', 'ACTIVE', 'I', 'INACTIVE', 'UNKNOWN') AS STATUS_DESC
  FROM EMP;

-- 使用CASE WHEN（兼容性更好）
SELECT EMP_ID,
       CASE STATUS
         WHEN 'A' THEN 'ACTIVE'
         WHEN 'I' THEN 'INACTIVE'
         ELSE 'UNKNOWN'
       END AS STATUS_DESC
  FROM EMP;
```

## 审查检查清单

1. 是否使用SELECT *（应明确指定列）
2. 是否存在隐式类型转换
3. 是否有LIKE前导%模糊匹配
4. 是否在索引列上使用函数
5. 是否缺失WHERE条件
6. 分页是否使用高效方式
7. 是否存在NOT IN与NULL值问题
8. 是否考虑达梦兼容模式特性
