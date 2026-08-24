---
name: "db-oceanbase-execute-oracle"
description: "OceanBase Oracle 租户 DDL/DML 执行技能。核心能力：DDL 执行（CREATE/ALTER/DROP TABLE、CREATE/DROP INDEX、TRUNCATE、CREATE/DROP VIEW、RENAME TABLE、CREATE/DROP SEQUENCE、CREATE/DROP SYNONYM）、DML 执行（SELECT/INSERT/UPDATE/DELETE/MERGE INTO）、执行前安全检查与影响范围预估、执行后数据校验。适用场景：OceanBase Oracle 租户日常表结构变更、数据查询与订正、批量数据操作、Oracle 兼容对象管理。功能限制：不执行 DROP TABLESPACE 等不可逆破坏性操作、不修改系统配置/参数、不执行 GRANT/REVOKE/KILL 等高危指令；所有变更操作前须通过安全检查清单、DELETE 必带 WHERE+ROWNUM。"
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
    desc: "目标 Oracle 租户名"
  - name: "schema_name"
    type: "string"
    required: false
    default: ""
    desc: "目标 Schema 名（可选，DDL/DML 操作时指定，Oracle 模式下等同于用户名）"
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
    desc: "操作类型：ddl（DDL 变更）/ dml_select（查询）/ dml_insert（插入）/ dml_update（更新）/ dml_delete（删除）/ dml_merge（MERGE INTO）"
support_db: oceanbase-4.x-oracle
safe_level: "modify"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase Oracle 租户 DDL/DML 执行

本技能为 OceanBase 4.x Oracle 租户提供 DDL 与 DML 执行能力，覆盖表结构变更、数据查询与订正、批量数据操作，以及 Oracle 兼容对象（SEQUENCE/SYNONYM）管理。所有变更操作前须通过安全检查清单，DELETE 必带 WHERE+ROWNUM。仅适用于 Oracle 租户模式。

---

## 核心能力
- **DDL 执行**：CREATE TABLE、ALTER TABLE、DROP TABLE、TRUNCATE TABLE、CREATE/DROP INDEX、CREATE/DROP VIEW、RENAME TABLE、CREATE/DROP SEQUENCE、CREATE/DROP SYNONYM
- **DML 执行**：SELECT、INSERT、UPDATE、DELETE、MERGE INTO（Oracle 风格的 UPSERT）
- **执行前安全检查**：租户状态检查、表大小评估、活跃事务检查、影响范围预估（SELECT COUNT）
- **执行后校验**：数据一致性校验、行数校验、表结构确认
- **OceanBase Oracle 特有功能**：分区表（RANGE/LIST/HASH）、压缩选项、SEQUENCE 管理、SYNONYM 管理、PL/SQL 匿名块

## 适用场景
- 日常 OceanBase Oracle 租户的表结构变更（新建表、修改列、增减索引、创建视图）
- 数据查询与核对（SELECT 数据探查、聚合统计、分布分析）
- 数据订正（安全 MERGE INTO、批量 UPDATE、安全批量 DELETE）
- Oracle 兼容对象管理（创建/删除 SEQUENCE、SYNONYM）
- 业务变更前的数据准备与变更后的数据校验
- 执行前影响范围预估（通过 SELECT COUNT 预估 DML 影响行数）

## 功能限制 / 安全边界
- 本技能为 modify 安全等级（tags: db-modify），执行 DDL/DML 变更操作
- **红线禁止**：不执行 DROP TABLESPACE（不可逆破坏性操作）
- 不修改系统配置/参数（`ALTER SYSTEM SET`）
- 不执行 GRANT/REVOKE/KILL 等高危指令
- DELETE 操作前必须先备份数据、且必带 WHERE 与 ROWNUM 限制
- 所有 DDL/DML 变更前须通过安全检查清单
- Oracle 模式不支持 LIMIT 语法，所有分页使用 `ROWNUM`
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x Oracle 租户，MySQL 租户请使用 `db-oceanbase-execute-mysql`

---

## 一、推理框架：DDL/DML 执行链

```
用户提出 OceanBase Oracle 租户 DDL/DML 执行需求
    |
    v
[1] 操作分类与意图识别
    | DDL：CREATE TABLE / ALTER TABLE / DROP TABLE / TRUNCATE / INDEX / VIEW / SEQUENCE / SYNONYM
    | DML：SELECT / INSERT / UPDATE / DELETE / MERGE INTO
    v
[2] 执行前安全检查
    | 租户存在性检查（Oracle 模式）
    | 实例状态检查（Uptime、连接数）
    | 表大小评估（DDL 场景）
    | 活跃事务检查（DML 场景）
    | 影响范围预估（DML 场景：SELECT COUNT）
    | Oracle 特有对象依赖检查（SEQUENCE/SYNONYM 引用关系）
    v
[3] 执行操作
    | DDL：直接执行 DDL 语句
    | DML：先预估影响范围，确认后分批执行（使用 ROWNUM 分页）
    v
[4] 执行后校验
    | 表结构确认（DDL：SELECT DBMS_METADATA.GET_DDL / DESC）
    | 数据一致性校验（DML：行数校验）
    | 影响行数确认（DML：SQL%ROWCOUNT / SELECT COUNT）
    | SEQUENCE 当前值校验
    v
[5] 产出执行报告
```

---

## 二、执行前安全检查

### 2.1 租户基本信息检查

```sql
-- 确认租户存在且为 Oracle 模式
SELECT
    TENANT_NAME,
    TENANT_TYPE,
    COMPATIBILITY_MODE,
    STATUS
FROM SYS.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}'
  AND COMPATIBILITY_MODE = 'ORACLE';
```

### 2.2 实例状态检查

```sql
-- 确认实例运行状态
SELECT
    TENANT_NAME,
    STATUS
FROM SYS.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}';
```

### 2.3 目标表信息检查（DDL 场景）

```sql
-- 查看表基本信息
SELECT
    OWNER,
    TABLE_NAME,
    TABLESPACE_NAME,
    NUM_ROWS,
    BLOCKS,
    LAST_ANALYZED
FROM SYS.DBA_TABLES
WHERE OWNER = '${schema_name}'
  AND TABLE_NAME = '${table_name}';

-- 查看表大小
SELECT
    SEGMENT_NAME,
    ROUND(BYTES / 1024 / 1024 / 1024, 2) AS size_gb
FROM SYS.DBA_SEGMENTS
WHERE OWNER = '${schema_name}'
  AND SEGMENT_NAME = '${table_name}';
```

### 2.4 活跃事务检查（DML 场景）

```sql
-- 检查当前活跃事务
SELECT
    TRANS_ID,
    SVR_IP,
    SVR_PORT,
    TRANS_STATE,
    ROUND((SYSDATE - CTX_CREATE_TIME) * 24 * 3600, 2) AS duration_seconds
FROM SYS.CDB_OB_TRANS_ALL
WHERE TENANT_NAME = '${tenant_name}'
  AND TRANS_STATE NOT IN ('COMMITTED', 'ABORTED');
```

### 2.5 影响范围预估（DML 场景）

```sql
-- 预估 UPDATE/DELETE 影响行数
SELECT COUNT(*) AS affected_rows
FROM ${schema_name}.${table_name}
WHERE ${where_condition};

-- 预估分批执行所需批次数
SELECT CEIL(COUNT(*) / 1000) AS estimated_batches
FROM ${schema_name}.${table_name}
WHERE ${where_condition};
```

### 2.6 Oracle 特有对象依赖检查

```sql
-- 检查 SEQUENCE 列表
SELECT
    SEQUENCE_OWNER,
    SEQUENCE_NAME,
    MIN_VALUE,
    MAX_VALUE,
    INCREMENT_BY,
    LAST_NUMBER
FROM SYS.DBA_SEQUENCES
WHERE SEQUENCE_OWNER = '${schema_name}';

-- 检查 SYNONYM 列表
SELECT
    OWNER,
    SYNONYM_NAME,
    TABLE_OWNER,
    TABLE_NAME
FROM SYS.DBA_SYNONYMS
WHERE OWNER = '${schema_name}';
```

---

## 三、DDL 执行

### 3.1 CREATE TABLE

```sql
-- 基础建表
CREATE TABLE ${schema_name}.${table_name} (
    id NUMBER(19) NOT NULL,
    name VARCHAR2(100) NOT NULL,
    status VARCHAR2(20) DEFAULT 'active',
    created_at TIMESTAMP DEFAULT SYSTIMESTAMP,
    updated_at TIMESTAMP DEFAULT SYSTIMESTAMP,
    CONSTRAINT pk_${table_name} PRIMARY KEY (id)
);

-- 添加注释
COMMENT ON TABLE ${schema_name}.${table_name} IS '表注释';
COMMENT ON COLUMN ${schema_name}.${table_name}.id IS '主键ID';
COMMENT ON COLUMN ${schema_name}.${table_name}.name IS '名称';

-- 带 OceanBase 特有选项的建表
CREATE TABLE ${schema_name}.${table_name} (
    id NUMBER(19) NOT NULL,
    data CLOB,
    created_at TIMESTAMP DEFAULT SYSTIMESTAMP,
    CONSTRAINT pk_${table_name} PRIMARY KEY (id)
) COMPRESSION = 'lz4_1.0'
  REPLICA_NUM = 3
  BLOCK_SIZE = 16384
  TABLEGROUP = '${tablegroup_name}';
```

### 3.2 分区表创建

```sql
-- RANGE 分区
CREATE TABLE ${schema_name}.${table_name} (
    id NUMBER(19) NOT NULL,
    order_date DATE NOT NULL,
    amount NUMBER(10, 2),
    CONSTRAINT pk_${table_name} PRIMARY KEY (id, order_date)
) PARTITION BY RANGE (order_date) (
    PARTITION p2023 VALUES LESS THAN (DATE '2024-01-01'),
    PARTITION p2024 VALUES LESS THAN (DATE '2025-01-01'),
    PARTITION p2025 VALUES LESS THAN (DATE '2026-01-01'),
    PARTITION p_future VALUES LESS THAN (MAXVALUE)
);

-- HASH 分区
CREATE TABLE ${schema_name}.${table_name} (
    id NUMBER(19) NOT NULL,
    name VARCHAR2(100),
    CONSTRAINT pk_${table_name} PRIMARY KEY (id)
) PARTITION BY HASH(id) PARTITIONS 8;

-- LIST 分区
CREATE TABLE ${schema_name}.${table_name} (
    id NUMBER(19) NOT NULL,
    region VARCHAR2(20),
    CONSTRAINT pk_${table_name} PRIMARY KEY (id, region)
) PARTITION BY LIST(region) (
    PARTITION p_east VALUES ('shanghai', 'hangzhou', 'nanjing'),
    PARTITION p_south VALUES ('guangzhou', 'shenzhen'),
    PARTITION p_other VALUES (DEFAULT)
);
```

### 3.3 ALTER TABLE

```sql
-- 添加列
ALTER TABLE ${schema_name}.${table_name}
    ADD (new_col VARCHAR2(50) DEFAULT NULL);

-- 删除列
ALTER TABLE ${schema_name}.${table_name}
    DROP COLUMN old_col;

-- 修改列属性
ALTER TABLE ${schema_name}.${table_name}
    MODIFY (name VARCHAR2(200));

-- 修改列类型
ALTER TABLE ${schema_name}.${table_name}
    MODIFY (amount NUMBER(12, 2));

-- 重命名列
ALTER TABLE ${schema_name}.${table_name}
    RENAME COLUMN old_name TO new_name;

-- 添加/删除默认值
ALTER TABLE ${schema_name}.${table_name}
    MODIFY (status DEFAULT 'active');
ALTER TABLE ${schema_name}.${table_name}
    MODIFY (status DEFAULT NULL);

-- 修改表选项
ALTER TABLE ${schema_name}.${table_name}
    COMPRESSION = 'zstd_1.0';
ALTER TABLE ${schema_name}.${table_name}
    REPLICA_NUM = 3;
```

### 3.4 索引操作

```sql
-- 创建普通索引
CREATE INDEX idx_column ON ${schema_name}.${table_name} (column_name);

-- 创建唯一索引
CREATE UNIQUE INDEX idx_unique ON ${schema_name}.${table_name} (column_name);

-- 创建复合索引
CREATE INDEX idx_composite ON ${schema_name}.${table_name} (col1, col2, col3);

-- 创建本地索引（分区表推荐）
CREATE INDEX idx_local ON ${schema_name}.${table_name} (column_name) LOCAL;

-- 创建全局索引
CREATE INDEX idx_global ON ${schema_name}.${table_name} (column_name) GLOBAL;

-- 删除索引
DROP INDEX idx_name;

-- 查看表上所有索引
SELECT
    INDEX_NAME,
    INDEX_TYPE,
    UNIQUENESS,
    STATUS,
    COLUMN_NAME,
    COLUMN_POSITION
FROM SYS.DBA_IND_COLUMNS
WHERE TABLE_OWNER = '${schema_name}'
  AND TABLE_NAME = '${table_name}'
ORDER BY INDEX_NAME, COLUMN_POSITION;
```

### 3.5 TRUNCATE TABLE

```sql
-- 清空表数据（不可回滚，保留表结构）
TRUNCATE TABLE ${schema_name}.${table_name};
```

### 3.6 DROP TABLE

```sql
-- 删除表（不可逆操作，执行前须确认备份）
DROP TABLE ${schema_name}.${table_name} CASCADE CONSTRAINTS;
```

### 3.7 RENAME TABLE

```sql
-- 重命名表
RENAME ${schema_name}.${old_table_name} TO ${new_table_name};
```

### 3.8 视图操作

```sql
-- 创建视图
CREATE VIEW ${schema_name}.${view_name} AS
SELECT col1, col2, col3
FROM ${schema_name}.${table_name}
WHERE status = 'active';

-- 删除视图
DROP VIEW ${schema_name}.${view_name};
```

### 3.9 SEQUENCE 操作

```sql
-- 创建序列
CREATE SEQUENCE ${schema_name}.${sequence_name}
    START WITH 1
    INCREMENT BY 1
    MINVALUE 1
    MAXVALUE 999999999999999999
    NOCYCLE
    CACHE 20;

-- 修改序列
ALTER SEQUENCE ${schema_name}.${sequence_name}
    INCREMENT BY 10
    MAXVALUE 999999999999999999;

-- 删除序列
DROP SEQUENCE ${schema_name}.${sequence_name};

-- 查看序列当前值
SELECT ${schema_name}.${sequence_name}.CURRVAL FROM DUAL;
SELECT ${schema_name}.${sequence_name}.NEXTVAL FROM DUAL;
```

### 3.10 SYNONYM 操作

```sql
-- 创建同义词
CREATE SYNONYM ${synonym_name} FOR ${schema_name}.${table_name};

-- 创建公共同义词
CREATE PUBLIC SYNONYM ${synonym_name} FOR ${schema_name}.${table_name};

-- 删除同义词
DROP SYNONYM ${synonym_name};
DROP PUBLIC SYNONYM ${synonym_name};
```

---

## 四、DML 执行

### 4.1 SELECT 查询

```sql
-- 基础查询（使用 ROWNUM 分页，Oracle 模式不支持 LIMIT）
SELECT *
FROM (
    SELECT col1, col2, col3
    FROM ${schema_name}.${table_name}
    WHERE ${where_condition}
    ORDER BY id DESC
) WHERE ROWNUM <= 100;

-- 聚合统计
SELECT
    status,
    COUNT(*) AS cnt,
    AVG(amount) AS avg_amount,
    SUM(amount) AS total_amount
FROM ${schema_name}.${table_name}
WHERE created_at >= SYSDATE - 30
GROUP BY status;

-- 数据分布探查
SELECT *
FROM (
    SELECT
        column_name,
        COUNT(*) AS cnt
    FROM ${schema_name}.${table_name}
    GROUP BY column_name
    ORDER BY cnt DESC
) WHERE ROWNUM <= 20;

-- 执行计划分析
EXPLAIN PLAN FOR
SELECT * FROM ${schema_name}.${table_name} WHERE ${where_condition};
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);
```

### 4.2 INSERT

```sql
-- 单行插入
INSERT INTO ${schema_name}.${table_name} (col1, col2, col3)
VALUES (val1, val2, val3);

-- 使用 SEQUENCE 插入
INSERT INTO ${schema_name}.${table_name} (id, name, created_at)
VALUES (${schema_name}.${sequence_name}.NEXTVAL, 'test_name', SYSTIMESTAMP);

-- 批量插入
INSERT ALL
    INTO ${schema_name}.${table_name} (col1, col2, col3) VALUES (val1_1, val1_2, val1_3)
    INTO ${schema_name}.${table_name} (col1, col2, col3) VALUES (val2_1, val2_2, val2_3)
    INTO ${schema_name}.${table_name} (col1, col2, col3) VALUES (val3_1, val3_2, val3_3)
SELECT 1 FROM DUAL;

-- INSERT ... SELECT（从其他表导入数据）
INSERT INTO ${schema_name}.${target_table} (col1, col2, col3)
SELECT col1, col2, col3
FROM ${schema_name}.${source_table}
WHERE ${where_condition}
  AND ROWNUM <= 10000;
```

### 4.3 MERGE INTO（Oracle 风格 UPSERT）

```sql
-- 存在则更新，不存在则插入
MERGE INTO ${schema_name}.${table_name} t
USING (
    SELECT 1001 AS id, 'new_name' AS name, 99.99 AS amount FROM DUAL
) s
ON (t.id = s.id)
WHEN MATCHED THEN UPDATE
    SET t.name = s.name,
        t.amount = s.amount,
        t.updated_at = SYSTIMESTAMP
WHEN NOT MATCHED THEN INSERT (id, name, amount, created_at, updated_at)
    VALUES (s.id, s.name, s.amount, SYSTIMESTAMP, SYSTIMESTAMP);
```

### 4.4 安全 UPDATE

```sql
-- 先查询影响范围
SELECT COUNT(*) AS affected_rows
FROM ${schema_name}.${table_name}
WHERE ${where_condition};

-- 分批 UPDATE（使用 ROWNUM 限制，每批 1000 行）
UPDATE ${schema_name}.${table_name}
SET status = 'archived',
    updated_at = SYSTIMESTAMP
WHERE ${where_condition}
  AND ROWNUM <= 1000;

-- 确认影响行数
COMMIT;
```

### 4.5 安全 DELETE

```sql
-- 变更前必须先备份数据
CREATE TABLE ${schema_name}.${table_name}_bak_${timestamp} AS
SELECT * FROM ${schema_name}.${table_name}
WHERE ${where_condition};

-- 先查询影响范围
SELECT COUNT(*) AS affected_rows
FROM ${schema_name}.${table_name}
WHERE ${where_condition};

-- 分批 DELETE（使用 ROWNUM 限制，每批 1000 行，必带 WHERE + ROWNUM）
DELETE FROM ${schema_name}.${table_name}
WHERE ${where_condition}
  AND ROWNUM <= 1000;

-- 确认影响行数
COMMIT;
```

---

## 五、执行后校验

### 5.1 DDL 执行后校验

```sql
-- 表结构确认
DESC ${schema_name}.${table_name};

-- 表 DDL 确认
SELECT DBMS_METADATA.GET_DDL('TABLE', '${table_name}', '${schema_name}') FROM DUAL;

-- 列信息确认
SELECT
    COLUMN_NAME,
    DATA_TYPE,
    DATA_LENGTH,
    NULLABLE,
    DATA_DEFAULT
FROM SYS.DBA_TAB_COLUMNS
WHERE OWNER = '${schema_name}'
  AND TABLE_NAME = '${table_name}'
ORDER BY COLUMN_ID;

-- 索引确认
SELECT
    INDEX_NAME,
    INDEX_TYPE,
    UNIQUENESS,
    STATUS
FROM SYS.DBA_INDEXES
WHERE OWNER = '${schema_name}'
  AND TABLE_NAME = '${table_name}';

-- 分区信息确认
SELECT
    TABLE_NAME,
    PARTITION_NAME,
    PARTITION_POSITION,
    NUM_ROWS
FROM SYS.DBA_TAB_PARTITIONS
WHERE TABLE_OWNER = '${schema_name}'
  AND TABLE_NAME = '${table_name}';

-- 视图定义确认
SELECT TEXT
FROM SYS.DBA_VIEWS
WHERE OWNER = '${schema_name}'
  AND VIEW_NAME = '${view_name}';

-- SEQUENCE 确认
SELECT *
FROM SYS.DBA_SEQUENCES
WHERE SEQUENCE_OWNER = '${schema_name}'
  AND SEQUENCE_NAME = '${sequence_name}';
```

### 5.2 DML 执行后校验

```sql
-- 行数确认
SELECT COUNT(*) AS current_rows
FROM ${schema_name}.${table_name};

-- 变更数据抽样确认
SELECT *
FROM (
    SELECT *
    FROM ${schema_name}.${table_name}
    WHERE ${where_condition}
) WHERE ROWNUM <= 10;

-- 备份表数据量确认（DELETE 场景）
SELECT COUNT(*) AS backup_rows
FROM ${schema_name}.${table_name}_bak_${timestamp};
```

---

## 六、DDL/DML 执行输出模板

```text
# OceanBase Oracle 租户 DDL/DML 执行报告

## 1. 租户信息
- 租户：{tenant_name}（Oracle 模式）
- Schema：{schema_name}
- 执行时间：{execution_time}

## 2. 操作详情
- 操作类型：{operation_type}（DDL / DML_SELECT / DML_INSERT / DML_UPDATE / DML_DELETE / DML_MERGE）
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
- SEQUENCE 当前值：{sequence_currval}（SEQUENCE 场景）

## 6. Oracle 租户特别提醒
- Oracle 模式使用 ROWNUM 限制分页，不支持 LIMIT 语法
- MERGE INTO 替代 MySQL 的 INSERT ON DUPLICATE KEY UPDATE
- SEQUENCE 当前值已记录，注意恢复后校对
- SYNONYM 引用关系已记录，对象重命名后需更新

## 7. 备注
- 备份表：{backup_table_name}（DELETE 场景）
- 回滚方案：{rollback_plan}
```

---

## 七、异常处理
- 租户不存在或非 Oracle 模式时，提示用户确认租户名和模式。
- 目标表不存在时，提示确认 Schema 名和表名。
- 活跃事务过多时（> 10），建议等待事务减少后再执行 DML 操作。
- DDL 执行失败时，返回结构化错误提示，检查表是否存在、列名是否冲突、索引名是否重复。
- UPDATE/DELETE 影响行数超出预期时，暂停执行并提示人工核对。
- Oracle 模式使用 `ROWNUM` 限制分页，不支持 `LIMIT` 语法，所有分页查询已使用 `ROWNUM`。
- TRUNCATE/DROP TABLE 执行前须二次确认，不可逆操作需用户明确授权。
- SEQUENCE 删除前确认无依赖对象引用。
- 本技能仅执行 DDL/DML 操作，不执行 DROP TABLESPACE、不修改系统配置、不执行 GRANT/REVOKE/KILL，单次执行耗时 ≤30s，无第三方依赖、无常驻逻辑。

## 八、输出格式
- 结构化输出 DDL/DML 执行报告，包含：
  - 租户信息与 Schema 信息
  - 操作类型与执行 SQL
  - 安全检查结果（租户状态/表大小/活跃事务/影响预估）
  - 执行结果（状态/影响行数/耗时）
  - 校验结果（DDL 表结构/DML 数据校验）
  - Oracle 租户特别提醒（ROWNUM/MERGE INTO/SEQUENCE/SYNONYM）
  - 回滚方案与备份表信息
- 标注租户模式为 Oracle 租户及执行时间