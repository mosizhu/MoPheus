---


name: "db-dm-online-ddl-plan"
description: "达梦大表在线DDL方案设计技能。核心能力：针对大表DDL生成在线变更方案——达梦在线DDL能力评估、分区管理方案、在线索引创建（CREATE INDEX ONLINE）、锁分析与限速策略、回滚方案。适用场景：大表加列/改类型/加索引等需在线变更的方案设计。禁用场景：不直接执行任何DDL、不修改表数据、不执行DROP TABLE；仅输出方案与命令步骤，由运维在低峰期执行。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
  - name: "table_name"
    type: "string"
    required: true
    default: ""
    desc: "目标表名（格式：schema.table）"
  - name: "ddl_sql"
    type: "string"
    required: true
    default: ""
    desc: "待执行的DDL语句（如：ALTER TABLE ... ADD COLUMN ...）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 大表在线DDL方案设计

> 针对大表DDL生成在线变更方案：达梦在线DDL能力评估、分区管理、在线索引创建、锁分析与限速、回滚策略。query 级方案，不直接执行。自包含。

## 核心能力
- 单一职责：大表在线DDL方案设计（能力评估 + 锁分析 + 回滚）。

## 适用场景
- 大表加列 / 改列类型 / 加索引等需在线变更的方案设计。

## 禁用场景
- 不直接执行任何DDL、不修改表数据、不执行DROP TABLE。
- 仅输出方案与命令步骤，由运维在低峰期、有备份前提下执行。

## 前置评估

```sql
-- 表大小评估（决定DDL方案）
SELECT TABLE_NAME, NUM_ROWS,
       ROUND(BYTES/1024/1024, 2) AS SIZE_MB
  FROM DBA_TABLES T
  JOIN DBA_SEGMENTS S ON S.SEGMENT_NAME = T.TABLE_NAME
 WHERE T.TABLE_NAME = '<table>';

-- 是否存在外键
SELECT CONSTRAINT_NAME, TABLE_NAME, R_CONSTRAINT_NAME
  FROM DBA_CONSTRAINTS
 WHERE R_TABLE_NAME = '<table>' OR TABLE_NAME = '<table>';

-- 是否已分区
SELECT TABLE_NAME, PARTITIONING_TYPE, PARTITION_COUNT
  FROM DBA_PART_TABLES
 WHERE TABLE_NAME = '<table>';

-- 当前锁情况
SELECT * FROM V$LOCK WHERE TABLE_ID = (
  SELECT OBJECT_ID FROM ALL_OBJECTS WHERE OBJECT_NAME = '<table>'
);
```

## 达梦在线DDL能力评估

| DDL类型 | 是否在线 | 锁级别 | 说明 |
|---------|---------|--------|------|
| ADD COLUMN（加列） | 在线 | 短期排他锁 | 仅更新数据字典，不锁全表 |
| DROP COLUMN（删列） | 在线 | 短期排他锁 | 逻辑删除，物理清理需后续操作 |
| MODIFY COLUMN（改类型） | 部分在线 | 排他锁 | 类型兼容可在线，不兼容需重建 |
| ADD INDEX（加索引） | 在线 | CREATE INDEX ONLINE | 不阻塞DML |
| ADD CONSTRAINT（加约束） | 在线 | 短期排他锁 | 仅数据字典操作 |
| DROP INDEX（删索引） | 在线 | 短期排他锁 | 快速完成 |
| RENAME COLUMN（重命名列） | 在线 | 短期排他锁 | 仅数据字典操作 |
| TRUNCATE TABLE | 不在线 | 排他锁 | 锁全表，大表慎用 |

## 方案A：加列（推荐，低成本）

```sql
-- 草案：仅输出，不执行
-- 加列（带默认值，达梦在线DDL）
ALTER TABLE <schema>.<table>
  ADD COLUMN new_col VARCHAR(50) DEFAULT NULL;

-- 加NOT NULL列（需先加列再加约束）
ALTER TABLE <schema>.<table> ADD COLUMN new_col INT DEFAULT 0;
-- 数据填充后添加约束
ALTER TABLE <schema>.<table> MODIFY new_col NOT NULL;
```
- 评估：加列为数据字典操作，大表也秒级完成。

## 方案B：加索引（CREATE INDEX ONLINE）

```sql
-- 草案：仅输出，不执行
-- 在线创建索引（不阻塞DML）
CREATE INDEX idx_<table>_<col> ON <schema>.<table>(<col>) ONLINE;

-- 评估索引创建进度
SELECT * FROM V$LONGOPS WHERE OPNAME LIKE '%CREATE INDEX%';
```
- 评估：大表索引创建可能耗时较长，ONLINE关键字确保不阻塞DML。
- 限速建议：在低峰期执行，监控IO和CPU。

## 方案C：改列类型（需评估兼容性）

```sql
-- 草案：仅输出，不执行
-- 类型兼容场景（如VARCHAR扩大长度）
ALTER TABLE <schema>.<table> MODIFY col VARCHAR(200);

-- 类型不兼容场景（需影子表方案）
-- 步骤1: 创建新表
CREATE TABLE <schema>.<table>_new AS SELECT * FROM <schema>.<table> WHERE 1=0;
ALTER TABLE <schema>.<table>_new MODIFY col <new_type>;
-- 步骤2: 应用双写或触发器同步增量
-- 步骤3: 分批迁移历史数据
INSERT INTO <schema>.<table>_new SELECT * FROM <schema>.<table> WHERE id BETWEEN 1 AND 100000;
-- 步骤4: 重命名切换
RENAME <schema>.<table> TO <table>_old;
RENAME <schema>.<table>_new TO <table>;
-- 回滚: RENAME还原
```

## 方案D：分区管理（大表分区操作）

```sql
-- 草案：仅输出，不执行
-- 新增分区
ALTER TABLE <schema>.<table> ADD PARTITION P202603
  VALUES LESS THAN (TO_DATE('2026-04-01','YYYY-MM-DD'));

-- 拆分分区
ALTER TABLE <schema>.<table> SPLIT PARTITION P2026
  AT (TO_DATE('2026-07-01','YYYY-MM-DD'))
  INTO (PARTITION P2026H1, PARTITION P2026H2);

-- 合并分区
ALTER TABLE <schema>.<table> MERGE PARTITIONS P202501, P202502
  INTO PARTITION P2025Q1;
```

## 关键技术点

| 关注点 | 处理建议 |
|--------|----------|
| 锁分析 | 达梦DDL加列为数据字典操作，加索引用ONLINE避免阻塞DML |
| 索引创建 | 大表用CREATE INDEX ONLINE，低峰期执行 |
| 影子表 | 类型不兼容时用影子表+双写+RENAME切换 |
| 分区操作 | ADD/SPLIT/MERGE分区为元数据操作，秒级完成 |
| 回滚 | 保留原表副本，RENAME可还原；DROP前先重命名 |
| 监控 | 评估期间查询V$LONGOPS监控进度 |

## 异常处理
- 本技能仅生成方案，不发起连接、不暴露报错栈。
- 强调执行前必须备份、在低峰期、监控负载与锁等待。
