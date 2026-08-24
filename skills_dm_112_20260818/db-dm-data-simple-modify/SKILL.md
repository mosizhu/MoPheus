---


name: "db-dm-data-simple-modify"
description: "达梦数据轻量变更技能。核心能力：数据查询与分布探查、MERGE INTO实现UPSERT、批量UPDATE带WHERE+LIMIT、安全批量DELETE带WHERE+LIMIT、变更影响范围预估、事务控制方案。适用场景：数据核对、安全订正少量数据、UPSERT操作。禁用场景：不执行TRUNCATE/DROP、不执行无WHERE的UPDATE/DELETE、DELETE前必须确认备份。"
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
# 达梦 数据轻量变更

对达梦数据库执行安全的数据变更操作，包括MERGE INTO实现UPSERT、带条件的批量UPDATE和安全批量DELETE，变更前进行影响范围评估。

## 核心能力
- 数据查询与分布探查
- 变更影响范围预估（SELECT先行）
- MERGE INTO实现UPSERT操作
- 批量UPDATE（带WHERE+LIMIT）
- 安全批量DELETE（带WHERE+LIMIT）
- 事务控制与回滚方案

## 适用场景
- 查看核对业务数据
- 探查数据分布
- 安全订正少量数据
- UPSERT操作（存在则更新，不存在则插入）
- 批量数据状态更新

## 禁用场景
- 不执行TRUNCATE/DROP等破坏性操作
- 不执行无WHERE的UPDATE/DELETE
- 不修改表结构/索引/配置
- DELETE前必须确认备份
- 大批量操作建议分批执行

## 数据探查与影响范围评估

```sql
-- 查询数据分布（变更前评估）
SELECT STATUS, COUNT(*) AS CNT
  FROM SCHEMA_NAME.TABLE_NAME
 GROUP BY STATUS
 ORDER BY CNT DESC;

-- 评估UPDATE影响范围
SELECT COUNT(*) AS AFFECTED_ROWS
  FROM SCHEMA_NAME.TABLE_NAME
 WHERE STATUS = 'PENDING'
   AND CREATE_DATE < TO_DATE('2024-01-01', 'YYYY-MM-DD');

-- 评估DELETE影响范围
SELECT COUNT(*) AS AFFECTED_ROWS
  FROM SCHEMA_NAME.TABLE_NAME
 WHERE STATUS = 'DELETED'
   AND CREATE_DATE < TO_DATE('2023-01-01', 'YYYY-MM-DD');

-- 查询样本数据（确认变更内容）
SELECT *
  FROM SCHEMA_NAME.TABLE_NAME
 WHERE STATUS = 'PENDING'
   AND CREATE_DATE < TO_DATE('2024-01-01', 'YYYY-MM-DD')
 LIMIT 10;
```

## MERGE INTO（UPSERT）

```sql
-- MERGE INTO: 存在则更新，不存在则插入
MERGE INTO SCHEMA_NAME.TARGET_TABLE T
USING (
  SELECT :KEY_ID AS KEY_ID,
         :COL1 AS COL1,
         :COL2 AS COL2
    FROM DUAL
) S
ON (T.KEY_ID = S.KEY_ID)
WHEN MATCHED THEN
  UPDATE SET T.COL1 = S.COL1,
             T.COL2 = S.COL2,
             T.UPDATE_TIME = SYSDATE
WHEN NOT MATCHED THEN
  INSERT (KEY_ID, COL1, COL2, CREATE_TIME, UPDATE_TIME)
  VALUES (S.KEY_ID, S.COL1, S.COL2, SYSDATE, SYSDATE);

-- 批量MERGE INTO（从源表同步数据）
MERGE INTO SCHEMA_NAME.TARGET_TABLE T
USING SCHEMA_NAME.SOURCE_TABLE S
ON (T.KEY_ID = S.KEY_ID)
WHEN MATCHED THEN
  UPDATE SET T.COL1 = S.COL1,
             T.COL2 = S.COL2,
             T.UPDATE_TIME = SYSDATE
WHEN NOT MATCHED THEN
  INSERT (KEY_ID, COL1, COL2, CREATE_TIME, UPDATE_TIME)
  VALUES (S.KEY_ID, S.COL1, S.COL2, SYSDATE, SYSDATE);

-- 回滚方案：
-- ROLLBACK; （在事务中执行，确认无误后COMMIT）
```

## 安全批量UPDATE

```sql
-- 步骤1: 评估影响范围
SELECT COUNT(*) AS AFFECTED_ROWS
  FROM SCHEMA_NAME.TABLE_NAME
 WHERE STATUS = 'PENDING'
   AND CREATE_DATE < TO_DATE('2024-01-01', 'YYYY-MM-DD');

-- 步骤2: 开启事务
-- BEGIN;

-- 步骤3: 分批UPDATE（每批1000行）
UPDATE SCHEMA_NAME.TABLE_NAME
   SET STATUS = 'PROCESSING',
       UPDATE_TIME = SYSDATE
 WHERE STATUS = 'PENDING'
   AND CREATE_DATE < TO_DATE('2024-01-01', 'YYYY-MM-DD')
   AND ROWNUM <= 1000;

-- 步骤4: 验证更新结果
SELECT STATUS, COUNT(*) AS CNT
  FROM SCHEMA_NAME.TABLE_NAME
 WHERE CREATE_DATE < TO_DATE('2024-01-01', 'YYYY-MM-DD')
 GROUP BY STATUS;

-- 步骤5: 确认无误后提交
-- COMMIT;
-- 如需回滚: ROLLBACK;
```

## 安全批量DELETE

```sql
-- 步骤1: 评估删除范围
SELECT COUNT(*) AS TO_DELETE_ROWS
  FROM SCHEMA_NAME.TABLE_NAME
 WHERE STATUS = 'ARCHIVED'
   AND CREATE_DATE < TO_DATE('2023-01-01', 'YYYY-MM-DD');

-- 步骤2: 确认备份（重要！）
-- 确认已有备份或数据已归档

-- 步骤3: 开启事务
-- BEGIN;

-- 步骤4: 分批DELETE（每批1000行）
DELETE FROM SCHEMA_NAME.TABLE_NAME
 WHERE STATUS = 'ARCHIVED'
   AND CREATE_DATE < TO_DATE('2023-01-01', 'YYYY-MM-DD')
   AND ROWNUM <= 1000;

-- 步骤5: 验证删除结果
SELECT COUNT(*) AS REMAINING_ROWS
  FROM SCHEMA_NAME.TABLE_NAME
 WHERE STATUS = 'ARCHIVED'
   AND CREATE_DATE < TO_DATE('2023-01-01', 'YYYY-MM-DD');

-- 步骤6: 确认无误后提交
-- COMMIT;
-- 如需回滚: ROLLBACK;
```

## 事务控制方案

```sql
-- 设置保存点
SAVEPOINT SP_BEFORE_CHANGE;

-- 执行数据变更
UPDATE SCHEMA_NAME.TABLE_NAME
   SET STATUS = 'ACTIVE'
 WHERE ID = &ID;

-- 验证变更
SELECT ID, STATUS FROM SCHEMA_NAME.TABLE_NAME WHERE ID = &ID;

-- 确认无误后提交
COMMIT;

-- 如需回滚到保存点
-- ROLLBACK TO SAVEPOINT SP_BEFORE_CHANGE;

-- 如需全部回滚
-- ROLLBACK;
```

## 使用CTE进行批量数据更新

```sql
-- 使用CTE批量更新（适合复杂条件）
WITH TARGET_ROWS AS (
  SELECT T.ROWID AS ROW_ID,
         T.STATUS,
         S.NEW_STATUS
    FROM SCHEMA_NAME.TARGET_TABLE T
    JOIN SCHEMA_NAME.SOURCE_TABLE S ON T.KEY_ID = S.KEY_ID
   WHERE T.STATUS != S.NEW_STATUS
)
UPDATE SCHEMA_NAME.TARGET_TABLE
   SET STATUS = (SELECT NEW_STATUS FROM TARGET_ROWS WHERE ROW_ID = ROWID)
 WHERE ROWID IN (SELECT ROW_ID FROM TARGET_ROWS)
   AND ROWNUM <= 1000;
```

## 变更检查清单

1. 变更前执行SELECT评估影响范围
2. DELETE前确认备份完整
3. 大批量操作分批执行（每批1000-5000行）
4. 使用事务控制，保留回滚能力
5. 变更后验证数据正确性
6. 确认无误后COMMIT
7. 记录变更日志
