---
name: "db-oceanbase-execute-mysql"
description: "OceanBase MySQL 租户 DDL/DML 执行技能。核心能力：DDL 执行（CREATE/ALTER/DROP TABLE、CREATE/DROP INDEX、TRUNCATE、CREATE/DROP VIEW、RENAME TABLE）、DML 执行（SELECT/INSERT/UPDATE/DELETE/UPSERT/REPLACE）、执行前安全检查与影响范围预估、执行后数据校验。适用场景：OceanBase MySQL 租户日常表结构变更、数据查询与订正、批量数据操作。功能限制：不执行 DROP DATABASE 等不可逆破坏性操作、不修改系统配置/参数、不执行 GRANT/REVOKE/KILL 等高危指令；所有变更操作前须通过安全检查清单、DELETE 必带 WHERE+LIMIT。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标 OceanBase 实例地址（host:port）"
  - name: "tenant_name"
    type: "string"
    required: true
    default: ""
    desc: "目标 MySQL 租户名"
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "目标数据库名（可选，DDL/DML 操作时指定）"
  - name: "table_name"
    type: "string"
    required: false
    default: ""
    desc: "目标表名（可选，DDL/DML 操作时指定）"
  - name: "sql_text"
    type: "string"
    required: false
    default: ""
    desc: "待执行的 SQL 语句，或待预估影响范围的 WHERE 条件（可选）"
  - name: "operation_type"
    type: "string"
    required: true
    default: ""
    desc: "操作类型：ddl（DDL 变更）/ dml_select（查询）/ dml_insert（插入）/ dml_update（更新）/ dml_delete（删除）/ dml_upsert（UPSERT）"
support_db: oceanbase-4.x-mysql
safe_level: "modify"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase MySQL 租户 DDL/DML 执行

本技能为 OceanBase 4.x MySQL 租户提供 DDL 与 DML 执行能力，覆盖表结构变更、数据查询与订正、批量数据操作。所有变更操作前须通过安全检查清单，DELETE 必带 WHERE+LIMIT。仅适用于 MySQL 租户模式。

---

## 核心能力
- **DDL 执行**：CREATE TABLE、ALTER TABLE、DROP TABLE、TRUNCATE TABLE、CREATE/DROP INDEX、CREATE/DROP VIEW、RENAME TABLE
- **DML 执行**：SELECT、INSERT、UPDATE、DELETE、UPSERT（INSERT ON DUPLICATE KEY UPDATE）、REPLACE
- **执行前安全检查**：租户状态检查、表大小评估、活跃事务检查、影响范围预估（SELECT COUNT）
- **执行后校验**：数据一致性校验、行数校验、CHECKSUM TABLE、表结构确认
- **OceanBase 特有 DDL**：分区表（RANGE/LIST/HASH/KEY）、压缩选项（COMPRESSION）、副本数（REPLICA_NUM）、表组（TABLEGROUP）

## 适用场景
- 日常 OceanBase MySQL 租户的表结构变更（新建表、修改列、增减索引、创建视图）
- 数据查询与核对（SELECT 数据探查、聚合统计、分布分析）
- 数据订正（安全 UPSERT、批量 UPDATE、安全批量 DELETE）
- 业务变更前的数据准备与变更后的数据校验
- 执行前影响范围预估（通过 SELECT COUNT 预估 DML 影响行数）

## 功能限制 / 安全边界
- 本技能为 modify 安全等级（tags: db-modify），执行 DDL/DML 变更操作
- **红线禁止**：不执行 DROP DATABASE（不可逆破坏性操作）
- 不修改系统配置/参数（`ALTER SYSTEM SET`）
- 不执行 GRANT/REVOKE/KILL 等高危指令
- DELETE 操作前必须先备份数据、且必带 WHERE 与 LIMIT
- 所有 DDL/DML 变更前须通过安全检查清单
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x MySQL 租户，Oracle 租户请使用 `db-oceanbase-execute-oracle`

---

## 一、推理框架：DDL/DML 执行链

```
用户提出 OceanBase MySQL 租户 DDL/DML 执行需求
    |
    v
[1] 操作分类与意图识别
    | DDL：CREATE TABLE / ALTER TABLE / DROP TABLE / TRUNCATE / INDEX / VIEW
    | DML：SELECT / INSERT / UPDATE / DELETE / UPSERT / REPLACE
    v
[2] 执行前安全检查
    | 租户存在性检查（MySQL 模式）
    | 实例状态检查（Uptime、连接数）
    | 表大小评估（DDL 场景）
    | 活跃事务检查（DML 场景）
    | 影响范围预估（DML 场景：SELECT COUNT）
    v
[3] 执行操作
    | DDL：直接执行 DDL 语句
    | DML：先预估影响范围，确认后分批执行
    v
[4] 执行后校验
    | 表结构确认（DDL：SHOW CREATE TABLE / DESC）
    | 数据一致性校验（DML：CHECKSUM TABLE / 行数校验）
    | 影响行数确认（DML：ROW_COUNT / SELECT COUNT）
    v
[5] 产出执行报告
```

---

## 二、执行前安全检查

### 2.1 租户基本信息检查

```sql
-- 确认租户存在且为 MySQL 模式
SELECT
    TENANT_NAME,
    TENANT_TYPE,
    COMPATIBILITY_MODE,
    STATUS
FROM oceanbase.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}'
  AND COMPATIBILITY_MODE = 'MYSQL';
```

### 2.2 实例状态检查

```sql
-- 确认实例运行状态
SELECT
    TENANT_NAME,
    STATUS,
    UPTIME
FROM oceanbase.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}';
```

### 2.3 目标表信息检查（DDL 场景）

```sql
-- 查看表基本信息
SELECT
    TABLE_NAME,
    TABLE_TYPE,
    ENGINE,
    ROUND(DATA_LENGTH / 1024 / 1024 / 1024, 2) AS data_gb,
    ROUND(INDEX_LENGTH / 1024 / 1024 / 1024, 2) AS index_gb,
    TABLE_ROWS
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = '${database_name}'
  AND TABLE_NAME = '${table_name}';
```

### 2.4 活跃事务检查（DML 场景）

```sql
-- 检查当前活跃事务
SELECT
    TRANS_ID,
    SVR_IP,
    SVR_PORT,
    TRANS_STATE,
    ROUND(TIMESTAMPDIFF(SECOND, CTX_CREATE_TIME, NOW()), 2) AS duration_seconds
FROM oceanbase.CDB_OB_TRANS_ALL
WHERE TENANT_NAME = '${tenant_name}'
  AND TRANS_STATE <> 'COMMITTED'
  AND TRANS_STATE <> 'ABORTED';
```

### 2.5 影响范围预估（DML 场景）

```sql
-- 预估 UPDATE/DELETE 影响行数
SELECT COUNT(*) AS affected_rows
FROM ${database_name}.${table_name}
WHERE ${where_condition};

-- 预估分批执行所需批次数
SELECT CEIL(COUNT(*) / 1000) AS estimated_batches
FROM ${database_name}.${table_name}
WHERE ${where_condition};
```

---

## 三、DDL 执行

### 3.1 CREATE TABLE

```sql
-- 基础建表
CREATE TABLE ${database_name}.${table_name} (
    id BIGINT NOT NULL AUTO_INCREMENT,
    name VARCHAR(100) NOT NULL,
    status VARCHAR(20) DEFAULT 'active',
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    INDEX idx_name (name),
    INDEX idx_status (status)
) DEFAULT CHARSET = utf8mb4
  COLLATE = utf8mb4_general_ci;

-- 带 OceanBase 特有选项的建表
CREATE TABLE ${database_name}.${table_name} (
    id BIGINT NOT NULL AUTO_INCREMENT,
    data JSON,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id)
) COMPRESSION = 'lz4_1.0'
  REPLICA_NUM = 3
  BLOCK_SIZE = 16384
  TABLEGROUP = '${tablegroup_name}';
```

### 3.2 分区表创建

```sql
-- RANGE 分区
CREATE TABLE ${database_name}.${table_name} (
    id BIGINT NOT NULL AUTO_INCREMENT,
    order_date DATE NOT NULL,
    amount DECIMAL(10, 2),
    PRIMARY KEY (id, order_date)
) PARTITION BY RANGE (YEAR(order_date)) (
    PARTITION p2023 VALUES LESS THAN (2024),
    PARTITION p2024 VALUES LESS THAN (2025),
    PARTITION p2025 VALUES LESS THAN (2026),
    PARTITION p_future VALUES LESS THAN MAXVALUE
);

-- HASH 分区
CREATE TABLE ${database_name}.${table_name} (
    id BIGINT NOT NULL AUTO_INCREMENT,
    name VARCHAR(100),
    PRIMARY KEY (id)
) PARTITION BY HASH(id) PARTITIONS 8;

-- KEY 分区
CREATE TABLE ${database_name}.${table_name} (
    id BIGINT NOT NULL AUTO_INCREMENT,
    name VARCHAR(100),
    PRIMARY KEY (id)
) PARTITION BY KEY(id) PARTITIONS 4;

-- LIST 分区
CREATE TABLE ${database_name}.${table_name} (
    id BIGINT NOT NULL AUTO_INCREMENT,
    region VARCHAR(20),
    PRIMARY KEY (id, region)
) PARTITION BY LIST(region) (
    PARTITION p_east VALUES IN ('shanghai', 'hangzhou', 'nanjing'),
    PARTITION p_south VALUES IN ('guangzhou', 'shenzhen'),
    PARTITION p_other VALUES IN (DEFAULT)
);
```

### 3.3 ALTER TABLE

```sql
-- 添加列
ALTER TABLE ${database_name}.${table_name}
    ADD COLUMN new_col VARCHAR(50) DEFAULT NULL;

-- 删除列
ALTER TABLE ${database_name}.${table_name}
    DROP COLUMN old_col;

-- 修改列属性（扩展 VARCHAR 长度）
ALTER TABLE ${database_name}.${table_name}
    MODIFY COLUMN name VARCHAR(200);

-- 修改列类型（谨慎执行，可能重建表）
ALTER TABLE ${database_name}.${table_name}
    MODIFY COLUMN amount DECIMAL(12, 2);

-- 重命名列
ALTER TABLE ${database_name}.${table_name}
    CHANGE COLUMN old_name new_name VARCHAR(100);

-- 添加/删除默认值
ALTER TABLE ${database_name}.${table_name}
    ALTER COLUMN status SET DEFAULT 'active';
ALTER TABLE ${database_name}.${table_name}
    ALTER COLUMN status DROP DEFAULT;

-- 修改表选项
ALTER TABLE ${database_name}.${table_name}
    COMPRESSION = 'zstd_1.0';
ALTER TABLE ${database_name}.${table_name}
    REPLICA_NUM = 3;
```

### 3.4 索引操作

```sql
-- 创建普通索引
CREATE INDEX idx_column ON ${database_name}.${table_name} (column_name);

-- 创建唯一索引
CREATE UNIQUE INDEX idx_unique ON ${database_name}.${table_name} (column_name);

-- 创建复合索引
CREATE INDEX idx_composite ON ${database_name}.${table_name} (col1, col2, col3);

-- 创建本地索引（分区表推荐）
CREATE INDEX idx_local ON ${database_name}.${table_name} (column_name) LOCAL;

-- 创建全局索引
CREATE INDEX idx_global ON ${database_name}.${table_name} (column_name) GLOBAL;

-- 删除索引
DROP INDEX idx_name ON ${database_name}.${table_name};
ALTER TABLE ${database_name}.${table_name} DROP INDEX idx_name;

-- 查看表上所有索引
SHOW INDEX FROM ${database_name}.${table_name};
```

### 3.5 TRUNCATE TABLE

```sql
-- 清空表数据（不可回滚，保留表结构）
TRUNCATE TABLE ${database_name}.${table_name};
```

### 3.6 DROP TABLE

```sql
-- 删除表（不可逆操作，执行前须确认备份）
DROP TABLE IF EXISTS ${database_name}.${table_name};
```

### 3.7 RENAME TABLE

```sql
-- 重命名表
RENAME TABLE ${database_name}.${old_table_name} TO ${database_name}.${new_table_name};
```

### 3.8 视图操作

```sql
-- 创建视图
CREATE VIEW ${database_name}.${view_name} AS
SELECT col1, col2, col3
FROM ${database_name}.${table_name}
WHERE status = 'active';

-- 删除视图
DROP VIEW IF EXISTS ${database_name}.${view_name};
```

---

## 四、DML 执行

### 4.1 SELECT 查询

```sql
-- 基础查询（强制 WHERE + LIMIT，避免全表扫描）
SELECT col1, col2, col3
FROM ${database_name}.${table_name}
WHERE ${where_condition}
ORDER BY id DESC
LIMIT 100;

-- 聚合统计
SELECT
    status,
    COUNT(*) AS cnt,
    AVG(amount) AS avg_amount,
    SUM(amount) AS total_amount
FROM ${database_name}.${table_name}
WHERE created_at >= DATE_SUB(NOW(), INTERVAL 30 DAY)
GROUP BY status;

-- 数据分布探查
SELECT
    column_name,
    COUNT(*) AS cnt
FROM ${database_name}.${table_name}
GROUP BY column_name
ORDER BY cnt DESC
LIMIT 20;

-- 执行计划分析
EXPLAIN SELECT * FROM ${database_name}.${table_name} WHERE ${where_condition};
```

### 4.2 INSERT

```sql
-- 单行插入
INSERT INTO ${database_name}.${table_name} (col1, col2, col3)
VALUES (val1, val2, val3);

-- 批量插入
INSERT INTO ${database_name}.${table_name} (col1, col2, col3)
VALUES
    (val1_1, val1_2, val1_3),
    (val2_1, val2_2, val2_3),
    (val3_1, val3_2, val3_3);

-- INSERT ... SELECT（从其他表导入数据）
INSERT INTO ${database_name}.${target_table} (col1, col2, col3)
SELECT col1, col2, col3
FROM ${database_name}.${source_table}
WHERE ${where_condition}
LIMIT 10000;
```

### 4.3 UPSERT（INSERT ON DUPLICATE KEY UPDATE）

```sql
-- 存在则更新，不存在则插入
INSERT INTO ${database_name}.${table_name} (id, name, amount, updated_at)
VALUES (1001, 'new_name', 99.99, NOW())
ON DUPLICATE KEY UPDATE
    name = VALUES(name),
    amount = VALUES(amount),
    updated_at = NOW();
```

### 4.4 REPLACE

```sql
-- 存在则先删除再插入（谨慎使用，会触发 DELETE + INSERT）
REPLACE INTO ${database_name}.${table_name} (id, name, amount)
VALUES (1001, 'new_name', 99.99);
```

### 4.5 安全 UPDATE

```sql
-- 先查询影响范围
SELECT COUNT(*) AS affected_rows
FROM ${database_name}.${table_name}
WHERE ${where_condition};

-- 分批 UPDATE（每批 1000 行）
UPDATE ${database_name}.${table_name}
SET status = 'archived',
    updated_at = NOW()
WHERE ${where_condition}
LIMIT 1000;

-- 确认影响行数
SELECT ROW_COUNT() AS updated_rows;
```

### 4.6 安全 DELETE

```sql
-- 变更前必须先备份数据
CREATE TABLE ${database_name}.${table_name}_bak_${timestamp} LIKE ${database_name}.${table_name};
INSERT INTO ${database_name}.${table_name}_bak_${timestamp}
SELECT * FROM ${database_name}.${table_name}
WHERE ${where_condition};

-- 先查询影响范围
SELECT COUNT(*) AS affected_rows
FROM ${database_name}.${table_name}
WHERE ${where_condition};

-- 分批 DELETE（每批 1000 行，必带 WHERE + LIMIT）
DELETE FROM ${database_name}.${table_name}
WHERE ${where_condition}
LIMIT 1000;

-- 确认影响行数
SELECT ROW_COUNT() AS deleted_rows;
```

---

## 五、执行后校验

### 5.1 DDL 执行后校验

```sql
-- 表结构确认
SHOW CREATE TABLE ${database_name}.${table_name};

-- 列信息确认
DESC ${database_name}.${table_name};

-- 索引确认
SHOW INDEX FROM ${database_name}.${table_name};

-- 分区信息确认
SELECT
    TABLE_NAME,
    PARTITION_NAME,
    PARTITION_METHOD,
    PARTITION_EXPRESSION,
    TABLE_ROWS
FROM information_schema.PARTITIONS
WHERE TABLE_SCHEMA = '${database_name}'
  AND TABLE_NAME = '${table_name}';

-- 视图定义确认
SHOW CREATE VIEW ${database_name}.${view_name};
```

### 5.2 DML 执行后校验

```sql
-- 数据校验
CHECKSUM TABLE ${database_name}.${table_name};

-- 行数确认
SELECT COUNT(*) AS current_rows
FROM ${database_name}.${table_name};

-- 变更数据抽样确认
SELECT *
FROM ${database_name}.${table_name}
WHERE ${where_condition}
LIMIT 10;

-- 备份表数据量确认（DELETE 场景）
SELECT COUNT(*) AS backup_rows
FROM ${database_name}.${table_name}_bak_${timestamp};
```

---

## 六、DDL/DML 执行输出模板

```text
# OceanBase MySQL 租户 DDL/DML 执行报告

## 1. 租户信息
- 租户：{tenant_name}（MySQL 模式）
- 数据库：{database_name}
- 执行时间：{execution_time}

## 2. 操作详情
- 操作类型：{operation_type}（DDL / DML_SELECT / DML_INSERT / DML_UPDATE / DML_DELETE / DML_UPSERT）
- 目标表：{table_name}
- 执行 SQL：
{executed_sql}

## 3. 安全检查
- 租户状态：{tenant_status}
- 表大小：{table_size_gb} GB
- 活跃事务：{active_transactions}
- 预估影响行数：{estimated_affected_rows}
- 预估分批次数：{estimated_batches}

## 4. 执行结果
- 执行状态：{execution_status}（成功 / 失败）
- 影响行数：{actual_affected_rows}
- 执行耗时：{duration_seconds} 秒

## 5. 校验结果
- 表结构校验：{ddl_verify_result}（DDL 场景）
- 数据校验：{dml_verify_result}（DML 场景）
- CHECKSUM：{checksum_value}

## 6. 备注
- 备份表：{backup_table_name}（DELETE 场景）
- 回滚方案：{rollback_plan}
```

---

## 七、异常处理
- 租户不存在或非 MySQL 模式时，提示用户确认租户名和模式。
- 目标表不存在时，提示确认数据库名和表名。
- 活跃事务过多时（> 10），建议等待事务减少后再执行 DML 操作。
- DDL 执行失败时，返回结构化错误提示，检查表是否存在、列名是否冲突、索引名是否重复。
- UPDATE/DELETE 影响行数超出预期时，暂停执行并提示人工核对。
- TRUNCATE/DROP TABLE 执行前须二次确认，不可逆操作需用户明确授权。
- 本技能仅执行 DDL/DML 操作，不执行 DROP DATABASE、不修改系统配置、不执行 GRANT/REVOKE/KILL，单次执行耗时 ≤30s，无第三方依赖、无常驻逻辑。

## 八、输出格式
- 结构化输出 DDL/DML 执行报告，包含：
  - 租户信息与数据库信息
  - 操作类型与执行 SQL
  - 安全检查结果（租户状态/表大小/活跃事务/影响预估）
  - 执行结果（状态/影响行数/耗时）
  - 校验结果（DDL 表结构/DML 数据校验）
  - 回滚方案与备份表信息
- 标注租户模式为 MySQL 租户及执行时间