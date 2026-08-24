---
name: "db-mysql-ddl-simple-modify"
description: "MySQL表结构查询与小表INSTANT DDL技能（可控轻量变更）。核心能力：查看表结构/建表语句、查询索引信息、检查INSTANT/INPLACE算法适用性、查询表分区与碎片、小表INSTANT DDL（加列/删列/列属性轻量调整）。适用场景：查看表结构、检查索引、评估DDL风险(参考)、小表INSTANT DDL。禁用场景：不执行大表DDL（须评估gh-ost/pt-osc，由online-ddl-plan负责）、不添加索引（索引创建归db-mysql-index-design唯一owner）、不执行DROP TABLE等破坏性操作。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "schema_name"
    type: "string"
    required: false
    default: ""
    desc: "目标数据库名（可选）"
  - name: "table_name"
    type: "string"
    required: false
    default: ""
    desc: "目标表名（可选）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 表结构查询与小表 INSTANT DDL

> 本技能执行小表 INSTANT DDL（加列/删列/列属性调整），并提供表结构/索引/碎片只读探查与 DDL 风险评估参考。大表 DDL 与索引创建不在本技能范围。本技能自包含。

## 核心能力
- 单一职责：表结构查询 + 小表 INSTANT DDL（可控轻量变更）。

## 适用场景
- 查看表结构/建表语句、检查索引、查询 INSTANT/INPLACE 适用性、查询表分区与碎片。
- 小表（<1GB）INSTANT 加列/删列、列属性轻量调整。

## 禁用场景 / 安全边界
- 不执行大表 DDL（须评估 gh-ost/pt-osc，由 online-ddl-plan 负责）。
- 不添加索引（索引创建归 db-mysql-index-design 唯一 owner）。
- 不执行 DROP TABLE 等破坏性操作；所有变更前有检查清单、后有验证、可追溯可回滚。

## 表结构与索引查询（只读）

```sql
DESC <database>.<table_name>;
SHOW CREATE TABLE <database>.<table_name>\G

SELECT COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COLUMN_DEFAULT, COLUMN_COMMENT
FROM information_schema.columns
WHERE table_schema = '<database>' AND table_name = '<table_name>' ORDER BY ORDINAL_POSITION;

SHOW INDEX FROM <database>.<table_name>;

SELECT PARTITION_NAME, PARTITION_METHOD, PARTITION_EXPRESSION, TABLE_ROWS, DATA_LENGTH
FROM information_schema.partitions
WHERE table_schema = '<database>' AND table_name = '<table_name>';

SELECT TABLE_NAME, DATA_LENGTH, INDEX_LENGTH, DATA_FREE,
       ROUND(DATA_FREE / (DATA_LENGTH + INDEX_LENGTH + 1) * 100, 2) AS frag_pct
FROM information_schema.tables
WHERE table_schema = '<database>' AND (TABLE_NAME = '<table_name>' OR '<table_name>' = '');
```

## INSTANT/INPLACE 适用性查询（只读）

```sql
SELECT VERSION();
SELECT NAME, TOTAL_ROW_VERSIONS,
    CASE WHEN TOTAL_ROW_VERSIONS >= 64 THEN '已达上限，暂不支持再INSTANT添加列'
         ELSE '支持INSTANT添加列' END AS '状态'
FROM information_schema.innodb_tables
WHERE NAME = '<database>/<table_name>';
```

## DDL 风险评估参考矩阵（仅参考，不执行变更）

| DDL操作 | 表大小 | 风险等级 | 评估建议 |
|---------|--------|---------|--------------|
| 添加列 | < 1GB | 低 | 可评估 ALGORITHM=INSTANT |
| 添加索引 | < 1GB | 低 | 由 db-mysql-index-design 负责 |
| 添加索引 | > 1GB | 高 | 由 online-ddl-plan 评估 pt-osc/gh-ost |
| 删除列 | 任意 | 高 | 须先确认无引用、低峰期、有回滚 |
| 修改列类型 | 任意 | 高 | 可能重建全表，评估 pt-osc |
| DROP TABLE | 任意 | 极高 | 红线禁止，须先备份、双重确认 |

## 轻量变更能力（小表 INSTANT DDL）

### 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SHOW STATUS LIKE 'Uptime'` | Uptime > 0 |
| 表大小 | `SELECT data_length+index_length FROM information_schema.tables` | < 1GB 或确认维护窗口 |
| 活跃事务 | `SELECT COUNT(*) FROM information_schema.innodb_trx` | = 0 |
| 复制状态 | `SHOW REPLICA STATUS` | 无延迟或暂停复制 |
| 备份 | 确认备份 | 24h内有备份 |

### 小表 INSTANT 加列/删列
```sql
-- 适用条件：MySQL 8.0.12+，表大小<1GB
ALTER TABLE test_db.test_table ADD COLUMN new_col VARCHAR(50) DEFAULT NULL, ALGORITHM=INSTANT;
ALTER TABLE test_db.test_table DROP COLUMN old_col, ALGORITHM=INSTANT;
```
**回滚**: `ALTER TABLE test_db.test_table DROP COLUMN new_col;`（加列回滚）

### 列属性轻量调整
```sql
-- 扩展 VARCHAR 长度（INPLACE，不锁表）
ALTER TABLE test_db.test_table MODIFY COLUMN name VARCHAR(200), ALGORITHM=INPLACE, LOCK=NONE;
-- 调整 NULL/DEFAULT
ALTER TABLE test_db.test_table MODIFY COLUMN age INT NOT NULL DEFAULT 0, ALGORITHM=INPLACE, LOCK=NONE;
```

### 变更后验证
```sql
SHOW CREATE TABLE test_db.test_table;
CHECK TABLE test_db.test_table;
SELECT COUNT(*) FROM test_db.test_table;
```

## 异常处理
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- ALTER 执行失败返回结构化错误提示，不暴露原始报错栈；INSTANT 达到行版本上限（64）时提示改用 INPLACE。
