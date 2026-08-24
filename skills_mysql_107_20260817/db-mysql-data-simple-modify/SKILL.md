---
name: "db-mysql-data-simple-modify"
description: "MySQL安全数据订正技能（可控轻量变更）。核心能力：单表/多表数据查询、数据分布探查、聚合统计、变更影响范围预估（SELECT），以及安全UPSERT执行、批量UPDATE（带WHERE+LIMIT）、安全批量DELETE（带WHERE+LIMIT）等可控数据订正。适用场景：查看核对业务数据、探查分布、预估UPDATE/DELETE影响范围、安全订正少量数据。禁用场景：不执行TRUNCATE/DROP等破坏性操作、不修改表结构/索引/会话/全局配置、不执行KILL/GRANT；DELETE前须备份且必带WHERE+LIMIT。"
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
  - name: "sql_text"
    type: "string"
    required: false
    default: ""
    desc: "待执行的查询语句，或待预估影响范围的WHERE条件（可选）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 安全数据订正

> 本技能执行可控轻量数据订正，用于查看数据、探查分布、预估变更影响范围并执行安全 UPSERT/UPDATE/DELETE。严格遵守出厂红线：不执行任何破坏性操作。

## 核心能力
- 单一职责：安全数据查询与轻量订正（可控轻量变更）。

## 适用场景
- 查看与核对业务数据、探查数据分布与取值构成。
- 通过 SELECT 预估 UPDATE/DELETE 潜在影响行数（不实际变更）。
- 安全 UPSERT、批量 UPDATE（带 WHERE+LIMIT）、安全批量 DELETE（带 WHERE+LIMIT）。

## 禁用场景 / 安全边界
- 不执行 TRUNCATE/DROP 等破坏性操作，不修改表结构、索引、会话或全局配置。
- 不执行 KILL、GRANT 等高危指令；DELETE 操作前必须先备份、且必带 WHERE 与 LIMIT。
- 所有变更前有检查清单、先查询影响范围、分批执行、变更后验证数据一致性。

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 备份 | 确认备份 | 24h内有备份 |
| 数据量 | `SELECT COUNT(*) FROM table` | 明确影响行数 |
| WHERE条件 | `SELECT COUNT(*) FROM table WHERE ...` | 确认命中行数 |
| 事务 | `SELECT COUNT(*) FROM information_schema.innodb_trx` | < 5 |

## 轻量变更能力

### 安全UPSERT
```sql
INSERT INTO test_db.users (id, name, email, updated_at)
VALUES (1001, '张三', 'zhangsan@example.com', NOW())
ON DUPLICATE KEY UPDATE
    name = VALUES(name), email = VALUES(email), updated_at = NOW();
-- 验证
SELECT * FROM test_db.users WHERE id = 1001;
```

### 安全批量UPDATE（带WHERE和LIMIT）
```sql
-- 先查询影响范围
SELECT COUNT(*) FROM test_db.users WHERE status = 'inactive' AND last_login < DATE_SUB(NOW(), INTERVAL 1 YEAR);
-- 分批UPDATE（每批1000行）
UPDATE test_db.users
SET status = 'archived', updated_at = NOW()
WHERE status = 'inactive' AND last_login < DATE_SUB(NOW(), INTERVAL 1 YEAR)
LIMIT 1000;
SHOW WARNINGS; SELECT ROW_COUNT();
```

### 安全批量DELETE（带WHERE和LIMIT）
```sql
SELECT COUNT(*) FROM test_db.logs WHERE created_at < DATE_SUB(NOW(), INTERVAL 90 DAY);
DELETE FROM test_db.logs
WHERE created_at < DATE_SUB(NOW(), INTERVAL 90 DAY)
LIMIT 1000;
SELECT ROW_COUNT();
```
**回滚思路**：DELETE 前先 `CREATE TABLE ..._bak LIKE ...; INSERT INTO ..._bak SELECT * WHERE ...;` 留存，便于误删恢复。

## 基础查询与影响预估（只读）

```sql
-- 基础查询（强制 WHERE + LIMIT）
SELECT * FROM <database>.<table_name> WHERE <condition> ORDER BY <column> LIMIT <n>;

-- 聚合统计
SELECT <column>, COUNT(*) AS '数量', AVG(<num>) AS '平均值'
FROM <database>.<table_name> WHERE <condition> GROUP BY <column>;

-- 变更影响范围预估（仅统计，不改数据）
SELECT COUNT(*) AS affected_rows FROM <database>.<table_name> WHERE <condition>;
SELECT CEIL(COUNT(*) / 1000) AS estimated_batches FROM <database>.<table_name> WHERE <condition>;

-- 数据分布探查
SELECT <column>, COUNT(*) AS cnt FROM <database>.<table_name> GROUP BY <column> ORDER BY cnt DESC LIMIT 20;

-- 执行计划分析
EXPLAIN SELECT * FROM <database>.<table_name> WHERE <condition>;
```

## 变更后验证
```sql
SELECT COUNT(*) FROM test_db.users WHERE status = 'archived';
SELECT * FROM test_db.users WHERE id = 1001;
CHECKSUM TABLE test_db.users;
```

## 异常处理
- 单条操作失败返回结构化错误提示，不暴露原始报错栈。
- 影响行数与预期不符时暂停并提示人工核对。
