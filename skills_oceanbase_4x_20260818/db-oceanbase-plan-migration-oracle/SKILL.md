---
name: "db-oceanbase-plan-migration-oracle"
description: "OceanBase Oracle 租户迁移方案技能。核心能力：迁移兼容性评估（SQL 语法/数据类型/PL 对象/函数/包/序列/同义词/DBLink）、源端信息采集（schema/数据量/对象清单）、迁移方案设计（全量+增量/数据校验/回滚）、迁移风险评估、迁移步骤规划（停机窗口/切换策略/回退方案）。适用场景：Oracle → OceanBase Oracle 租户迁移评估与方案设计、RAC/单实例 Oracle 迁移至 OceanBase、迁移可行性分析、迁移成本与周期评估。功能限制：本技能仅做迁移方案设计与评估，不执行实际数据迁移操作、不创建目标对象、不启动迁移任务。"
version: "v1.0.0"
tags: db-query
params:
  - name: "source_host"
    type: "string"
    required: true
    default: ""
    desc: "源端 Oracle 实例地址（host:port/service_name）"
  - name: "target_host"
    type: "string"
    required: true
    default: ""
    desc: "目标 OceanBase 实例地址（host:port）"
  - name: "source_schema"
    type: "string"
    required: false
    default: ""
    desc: "源端 Oracle Schema 名（可选，不填则评估所有业务 Schema）"
  - name: "target_tenant_name"
    type: "string"
    required: false
    default: ""
    desc: "目标 OceanBase Oracle 租户名（可选）"
  - name: "migration_tool"
    type: "string"
    required: false
    default: "oms"
    desc: "迁移工具选择：oms（OMS 迁移服务）/ obloader（OBLoader）/ dts（DTS）"
  - name: "assessment_depth"
    type: "string"
    required: false
    default: "full"
    desc: "评估深度：quick（快速评估）/ full（完整评估，含 PL 对象级兼容性）"
support_db: oceanbase-4.x-oracle
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase Oracle 租户迁移方案

本技能为只读评估与方案设计技能，基于源端 Oracle 和目标端 OceanBase Oracle 租户进行迁移兼容性评估、方案规划与风险分析，产出结构化迁移方案（不执行任何实际迁移操作）。仅适用于 Oracle 租户模式。

---

## 核心能力
- 源端信息采集：Schema 清单、表结构、数据量、索引、视图、物化视图、存储过程/函数/包、序列、同义词、DBLink、触发器、类型、分区表
- 迁移兼容性评估：SQL 语法兼容性、数据类型映射、PL/SQL 兼容性、Oracle 特有对象兼容性（包/序列/同义词/DBLink/物化视图/高级队列等）
- 目标端资源配置建议：CPU、内存、磁盘容量估算、租户规格建议
- 迁移方案设计：全量迁移 + 增量同步策略、数据校验方案、切换与回滚方案
- 迁移风险评估：兼容性风险、PL/SQL 改造风险、性能风险、数据一致性风险、业务中断风险
- 迁移步骤规划：迁移前准备、结构迁移、全量迁移、增量同步、PL 对象迁移、数据校验、切换、回退

## 适用场景
- Oracle（RAC/单实例/Exadata）迁移至 OceanBase Oracle 租户的前期评估与方案设计
- 迁移可行性分析（兼容性、性能、成本）
- 迁移步骤与停机窗口规划
- 迁移风险评估与应对策略制定
- 迁移工具选型（OMS / OBLoader / DTS）
- Oracle 特有对象（包/序列/同义词/DBLink/物化视图）迁移评估

## 功能限制 / 安全边界
- 不执行实际数据迁移操作（不启动 OMS 任务、不执行 expdp/impdp/obloader）
- 不创建目标端数据库对象（不执行 CREATE TABLE / CREATE INDEX 等 DDL）
- 不修改源端或目标端配置
- 不执行数据校验（不进行数据比对）
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 Oracle → OceanBase Oracle 租户迁移场景，MySQL 租户请使用 `db-oceanbase-plan-migration-mysql`

---

## 一、推理框架：迁移方案设计链

```
用户提出 Oracle → OceanBase Oracle 租户迁移需求
    |
    v
[1] 源端信息采集
    | 获取 Schema 清单、表清单、数据量、对象清单
    | 获取表结构（DDL）、索引、约束、注释
    | 获取 PL 对象：存储过程/函数/包/包体/类型/类型体
    | 获取 Oracle 特有对象：序列/同义词/DBLink/物化视图/触发器/目录对象/高级队列/Java 源
    v
[2] 兼容性评估
    | 数据类型映射（Oracle → OceanBase Oracle 模式兼容性）
    | SQL 语法兼容性检查（DML/DDL/查询/Oracle 特有语法）
    | PL/SQL 兼容性（包/存储过程/函数/类型/触发器）
    | 内置函数兼容性（Oracle 特有函数 vs OceanBase 支持度）
    | Oracle 特有对象兼容性（物化视图/DBLink/同义词/高级队列/外部表）
    v
[3] 目标端资源规划
    | 基于源端数据量估算目标端所需 CPU、内存、磁盘
    | 租户规格建议（unit_num / unit_config）
    | 表分组与分区策略建议
    | 表空间映射（Oracle 表空间 → OceanBase 资源池）
    v
[4] 迁移方案设计
    | 迁移工具选型（OMS / OBLoader / DTS）
    | 全量迁移策略（并行度、分批策略、大表处理、LOB 处理）
    | 增量同步策略（LogMiner / OGG / OMS 实时同步）
    | PL 对象迁移策略（自动迁移 vs 手动改写）
    | 数据校验方案（行数校验 / 全量校验 / 抽样校验）
    | 切换策略（停写→数据补齐→校验→切换→回退窗口）
    v
[5] 风险评估
    | 兼容性风险（不支持的功能、语法差异、PL/SQL 改写量）
    | 性能风险（大表迁移耗时、增量延迟、LOB 迁移）
    | 数据一致性风险（校验偏差、序列值跳号）
    | 业务中断风险（停机窗口不足、回退复杂度）
    v
[6] 产出迁移方案文档
```

---

## 二、核心采集视图与 SQL

### 2.1 源端 Oracle 信息采集

#### Schema 清单

```sql
SELECT
    USERNAME,
    ACCOUNT_STATUS,
    DEFAULT_TABLESPACE,
    TEMPORARY_TABLESPACE,
    CREATED,
    PROFILE
FROM DBA_USERS
WHERE USERNAME NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'GSMADMIN_INTERNAL', 'REMOTE_SCHEDULER_AGENT',
    'DVF', 'DVSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY USERNAME;
```

#### 表清单与数据量

```sql
SELECT
    OWNER,
    TABLE_NAME,
    TABLESPACE_NAME,
    NUM_ROWS,
    ROUND(SUM(BYTES) / 1024 / 1024, 2) AS total_mb,
    PARTITIONED,
    TEMPORARY,
    LAST_ANALYZED
FROM DBA_TABLES t
LEFT JOIN DBA_SEGMENTS s
    ON t.OWNER = s.OWNER AND t.TABLE_NAME = s.SEGMENT_NAME AND s.SEGMENT_TYPE = 'TABLE'
WHERE t.OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
GROUP BY OWNER, TABLE_NAME, TABLESPACE_NAME, NUM_ROWS, PARTITIONED, TEMPORARY, LAST_ANALYZED
ORDER BY total_mb DESC;
```

#### 表结构 DDL

```sql
SELECT DBMS_METADATA.GET_DDL('TABLE', '${table_name}', '${owner}') AS ddl FROM DUAL;
```

#### 索引信息

```sql
SELECT
    OWNER,
    TABLE_NAME,
    INDEX_NAME,
    INDEX_TYPE,
    UNIQUENESS,
    STATUS,
    VISIBILITY,
    PARTITIONED,
    NUM_ROWS,
    LAST_ANALYZED
FROM DBA_INDEXES
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY OWNER, TABLE_NAME, INDEX_NAME;
```

#### 约束信息

```sql
SELECT
    OWNER,
    CONSTRAINT_NAME,
    TABLE_NAME,
    CONSTRAINT_TYPE,
    STATUS,
    DEFERRABLE,
    DEFERRED,
    VALIDATED,
    SEARCH_CONDITION
FROM DBA_CONSTRAINTS
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY OWNER, TABLE_NAME, CONSTRAINT_TYPE, CONSTRAINT_NAME;
```

#### 视图清单

```sql
SELECT
    OWNER,
    VIEW_NAME,
    TEXT_LENGTH,
    READ_ONLY,
    EDITIONABLE
FROM DBA_VIEWS
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY OWNER, VIEW_NAME;
```

#### 物化视图清单

```sql
SELECT
    OWNER,
    MVIEW_NAME,
    CONTAINER_NAME,
    QUERY_LEN,
    REFRESH_METHOD,
    REFRESH_MODE,
    BUILD_MODE,
    FAST_REFRESHABLE,
    LAST_REFRESH_DATE,
    STALENESS,
    COMPILE_STATE
FROM DBA_MVIEWS
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY OWNER, MVIEW_NAME;
```

#### 序列清单

```sql
SELECT
    SEQUENCE_OWNER,
    SEQUENCE_NAME,
    MIN_VALUE,
    MAX_VALUE,
    INCREMENT_BY,
    CYCLE_FLAG,
    ORDER_FLAG,
    CACHE_SIZE,
    LAST_NUMBER
FROM DBA_SEQUENCES
WHERE SEQUENCE_OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY SEQUENCE_OWNER, SEQUENCE_NAME;
```

#### 同义词清单

```sql
SELECT
    OWNER,
    SYNONYM_NAME,
    TABLE_OWNER,
    TABLE_NAME,
    DB_LINK
FROM DBA_SYNONYMS
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY OWNER, SYNONYM_NAME;
```

#### DBLink 清单

```sql
SELECT
    OWNER,
    DB_LINK,
    USERNAME,
    HOST,
    CREATED
FROM DBA_DB_LINKS
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY OWNER, DB_LINK;
```

#### 存储过程/函数/包/包体

```sql
SELECT
    OWNER,
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS,
    CREATED,
    LAST_DDL_TIME
FROM DBA_OBJECTS
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
AND OBJECT_TYPE IN ('PROCEDURE', 'FUNCTION', 'PACKAGE', 'PACKAGE BODY', 'TYPE', 'TYPE BODY')
ORDER BY OWNER, OBJECT_TYPE, OBJECT_NAME;
```

#### 触发器清单

```sql
SELECT
    OWNER,
    TRIGGER_NAME,
    TRIGGER_TYPE,
    TRIGGERING_EVENT,
    TABLE_OWNER,
    TABLE_NAME,
    STATUS,
    ACTION_TYPE
FROM DBA_TRIGGERS
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY OWNER, TABLE_NAME, TRIGGER_NAME;
```

#### 分区表信息

```sql
SELECT
    OWNER,
    TABLE_NAME,
    PARTITIONING_TYPE,
    SUBPARTITIONING_TYPE,
    PARTITION_COUNT,
    DEF_TABLESPACE_NAME
FROM DBA_PART_TABLES
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY OWNER, TABLE_NAME;
```

#### 无主键表检查

```sql
SELECT
    OWNER,
    TABLE_NAME,
    NUM_ROWS,
    TEMPORARY
FROM DBA_TABLES t
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
AND NOT EXISTS (
    SELECT 1 FROM DBA_CONSTRAINTS c
    WHERE c.OWNER = t.OWNER
      AND c.TABLE_NAME = t.TABLE_NAME
      AND c.CONSTRAINT_TYPE = 'P'
)
ORDER BY NUM_ROWS DESC NULLS LAST;
```

#### 数据类型分布

```sql
SELECT
    OWNER,
    DATA_TYPE,
    COUNT(*) AS column_count
FROM DBA_TAB_COLUMNS
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
GROUP BY OWNER, DATA_TYPE
ORDER BY OWNER, column_count DESC;
```

#### 大表 TOP N

```sql
SELECT
    OWNER,
    TABLE_NAME,
    NUM_ROWS,
    ROUND(SUM(BYTES) / 1024 / 1024 / 1024, 2) AS total_gb
FROM DBA_TABLES t
LEFT JOIN DBA_SEGMENTS s
    ON t.OWNER = s.OWNER AND t.TABLE_NAME = s.SEGMENT_NAME AND s.SEGMENT_TYPE = 'TABLE'
WHERE t.OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
GROUP BY OWNER, TABLE_NAME, NUM_ROWS
ORDER BY total_gb DESC
  AND ROWNUM <= ${top_n};
```

#### LOB 字段检查

```sql
SELECT
    OWNER,
    TABLE_NAME,
    COLUMN_NAME,
    SEGMENT_NAME,
    INDEX_NAME,
    IN_ROW,
    SECUREFILE,
    RETENTION
FROM DBA_LOBS
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY OWNER, TABLE_NAME, COLUMN_NAME;
```

#### 高级队列（AQ）

```sql
SELECT
    OWNER,
    NAME,
    QUEUE_TYPE,
    QUEUE_TABLE,
    ENQUEUE_ENABLED,
    DEQUEUE_ENABLED,
    RETENTION
FROM DBA_QUEUES
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
ORDER BY OWNER, NAME;
```

#### Java 源对象

```sql
SELECT
    OWNER,
    NAME,
    TYPE,
    STATUS,
    CREATED,
    LAST_DDL_TIME
FROM DBA_OBJECTS
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
AND OBJECT_TYPE IN ('JAVA CLASS', 'JAVA SOURCE', 'JAVA RESOURCE')
ORDER BY OWNER, OBJECT_TYPE, OBJECT_NAME;
```

#### 目录对象

```sql
SELECT
    OWNER,
    DIRECTORY_NAME,
    DIRECTORY_PATH
FROM DBA_DIRECTORIES
ORDER BY OWNER, DIRECTORY_NAME;
```

### 2.2 目标端 OceanBase 信息采集

#### 目标租户信息

```sql
SELECT
    TENANT_NAME,
    TENANT_TYPE,
    COMPATIBILITY_MODE,
    STATUS,
    CREATE_TIME
FROM SYS.DBA_OB_TENANTS
WHERE TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND COMPATIBILITY_MODE = 'ORACLE'
ORDER BY TENANT_NAME;
```

#### 目标租户资源规格

```sql
SELECT
    t.TENANT_NAME,
    u.UNIT_ID,
    u.ZONE,
    ROUND(u.MAX_CPU, 2) AS max_cpu,
    ROUND(u.MIN_CPU, 2) AS min_cpu,
    ROUND(u.MAX_MEMORY / 1024 / 1024 / 1024, 2) AS max_mem_gb,
    ROUND(u.MAX_DISK_SIZE / 1024 / 1024 / 1024, 2) AS max_disk_gb
FROM SYS.GV$OB_UNITS u
JOIN SYS.DBA_OB_TENANTS t ON u.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
ORDER BY t.TENANT_NAME, u.ZONE;
```

#### 已存在对象检查（避免冲突）

```sql
SELECT
    OWNER,
    OBJECT_TYPE,
    COUNT(*) AS object_count
FROM SYS.DBA_OBJECTS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
GROUP BY OWNER, OBJECT_TYPE
ORDER BY OWNER, object_count DESC;
```

---

## 三、迁移兼容性评估

### 3.1 数据类型兼容性映射

| Oracle 数据类型 | OceanBase Oracle 模式 | 兼容性 | 备注 |
|----------------|----------------------|--------|------|
| CHAR(N) | CHAR(N) | 完全兼容 | N≤2000 |
| VARCHAR2(N) | VARCHAR2(N) | 完全兼容 | N≤32767 |
| NVARCHAR2(N) | NVARCHAR2(N) | 完全兼容 | — |
| NUMBER | NUMBER | 完全兼容 | — |
| NUMBER(P,S) | NUMBER(P,S) | 完全兼容 | — |
| BINARY_FLOAT | BINARY_FLOAT | 完全兼容 | — |
| BINARY_DOUBLE | BINARY_DOUBLE | 完全兼容 | — |
| FLOAT | FLOAT | 完全兼容 | — |
| DATE | DATE | 完全兼容 | — |
| TIMESTAMP | TIMESTAMP | 完全兼容 | 支持 0-9 精度 |
| TIMESTAMP WITH TIME ZONE | TIMESTAMP WITH TIME ZONE | 完全兼容 | — |
| TIMESTAMP WITH LOCAL TIME ZONE | TIMESTAMP WITH LOCAL TIME ZONE | 完全兼容 | — |
| INTERVAL YEAR TO MONTH | INTERVAL YEAR TO MONTH | 完全兼容 | — |
| INTERVAL DAY TO SECOND | INTERVAL DAY TO SECOND | 完全兼容 | — |
| CLOB | CLOB | 完全兼容 | — |
| NCLOB | NCLOB | 完全兼容 | — |
| BLOB | BLOB | 完全兼容 | — |
| RAW(N) | RAW(N) | 完全兼容 | — |
| LONG | LONG | 部分兼容 | 建议迁移为 CLOB |
| LONG RAW | LONG RAW | 部分兼容 | 建议迁移为 BLOB |
| ROWID | ROWID | 部分兼容 | OceanBase ROWID 格式不同 |
| UROWID | — | 不支持 | 索引组织表（IOT）不支持 |
| XMLTYPE | — | 不支持 | 需迁移为 CLOB，XML 函数需改造 |
| BFILE | — | 不支持 | 外部文件引用不支持 |
| 自定义类型（TYPE） | 自定义类型 | 部分兼容 | 需逐一验证，注意嵌套表/VARRAY |
| 嵌套表（NESTED TABLE） | — | 不支持 | 需改造为关联表 |
| VARRAY | — | 不支持 | 需改造为关联表 |

### 3.2 SQL 语法兼容性检查要点

| 语法类别 | 检查项 | 风险等级 | 说明 |
|----------|--------|---------|------|
| 查询 | CONNECT BY 层次查询 | 低 | 完全兼容 |
| 查询 | START WITH ... CONNECT BY | 低 | 完全兼容 |
| 分析函数 | ROW_NUMBER/RANK/DENSE_RANK/LEAD/LAG | 低 | 完全兼容 |
| 分析函数 | LISTAGG | 低 | 完全兼容 |
| 分析函数 | PIVOT / UNPIVOT | 低 | 完全兼容 |
| DML | MERGE INTO | 低 | 完全兼容 |
| DML | INSERT ALL / INSERT FIRST | 中 | 部分限制，需验证 |
| DML | 多表 INSERT | 中 | 部分限制 |
| DDL | CREATE TABLE ... AS SELECT | 低 | 完全兼容 |
| DDL | 闪回查询（AS OF TIMESTAMP/SCN） | 低 | 完全兼容 |
| DDL | FLASHBACK TABLE | 中 | 回收站机制不同 |
| DDL | CREATE TABLE ... ORGANIZATION INDEX (IOT) | 不支持 | 索引组织表不支持 |
| DDL | 外部表（EXTERNAL TABLE） | 不支持 | 需改造 |
| DDL | 全局临时表（GLOBAL TEMPORARY TABLE） | 中 | 行为差异 |
| 事务 | 自治事务（PRAGMA AUTONOMOUS_TRANSACTION） | 中 | 部分支持 |
| 提示 | 优化器提示（/*+ ... */） | 中 | 部分 Oracle 提示不生效 |

### 3.3 PL/SQL 兼容性评估

| 特性 | 兼容性 | 风险等级 | 说明 |
|------|--------|---------|------|
| 基础 PL/SQL 语法 | 高 | 低 | 变量、循环、条件判断、异常处理 |
| 游标 (CURSOR) | 高 | 低 | 显式/隐式游标、游标 FOR 循环 |
| 包 (PACKAGE) | 高 | 低 | 包规范/包体基本兼容 |
| 存储过程 (PROCEDURE) | 高 | 低 | 基本兼容 |
| 函数 (FUNCTION) | 高 | 低 | 基本兼容 |
| 触发器 (TRIGGER) | 中 | 中 | 复合触发器、INSTEAD OF 有限制 |
| 类型 (TYPE) | 中 | 中 | 嵌套表/VARRAY 不支持 |
| BULK COLLECT / FORALL | 中 | 中 | 基本支持，有性能差异 |
| 动态 SQL (EXECUTE IMMEDIATE) | 中 | 中 | 基本支持，部分限制 |
| UTL_FILE 包 | 中 | 中 | 需要目录对象，路径管理不同 |
| DBMS_SCHEDULER | 中 | 中 | 部分兼容，需改用 OceanBase 定时任务 |
| DBMS_LOB | 高 | 低 | 基本兼容 |
| DBMS_SQL | 中 | 中 | 部分兼容 |
| DBMS_OUTPUT | 高 | 低 | 完全兼容 |
| DBMS_STATS | 中 | 中 | 部分兼容，需改用 OceanBase 统计信息 |
| DBMS_CRYPTO | 中 | 中 | 部分兼容 |
| DBMS_JOB | 中 | 中 | 部分兼容，建议改用 DBMS_SCHEDULER |
| UTL_RAW | 高 | 低 | 基本兼容 |
| UTL_SMTP / UTL_MAIL | 低 | 高 | 不支持，需外部实现 |
| UTL_HTTP | 低 | 高 | 不支持，需外部实现 |
| 自治事务 | 中 | 中 | 部分支持 |
| 管道（PIPE） | 不支持 | 高 | 不支持 |
| 高级队列（AQ） | 不支持 | 高 | 不支持 |

### 3.4 Oracle 特有对象兼容性矩阵

| 对象类型 | 兼容性 | 风险 | 迁移建议 |
|----------|--------|------|---------|
| 表结构 | 高 | 低 | 直接迁移，注意无主键表 |
| 主键/唯一键/外键 | 高 | 低 | 直接迁移 |
| 普通索引 | 高 | 低 | 直接迁移 |
| 位图索引 (BITMAP INDEX) | 中 | 中 | 需评估是否改用 B+Tree |
| 函数索引 | 中 | 中 | 部分支持，需验证 |
| 域索引 (DOMAIN INDEX) | 不支持 | 高 | 无法迁移 |
| 视图 | 高 | 低 | 基本兼容 |
| 物化视图 | 中 | 中 | 刷新方式有限制 |
| 序列 | 高 | 低 | 基本兼容，注意 CACHE/ORDER |
| 同义词 | 高 | 低 | 私有/公共同义词基本兼容 |
| DBLink | 中 | 高 | OceanBase 4.x 支持，但 Oracle 异构 DBLink 需验证 |
| 包/包体 | 中 | 中 | 需逐一验证，注意 Oracle 特有包依赖 |
| 触发器 | 中 | 中 | 需逐一验证 |
| 外部表 | 不支持 | 高 | 需改造 |
| 索引组织表 (IOT) | 不支持 | 高 | 需改造为堆表 |
| 高级队列 (AQ) | 不支持 | 高 | 需改造 |
| Java 存储过程 | 不支持 | 高 | 需改造 |
| 目录对象 | 中 | 中 | 需重新创建 |
| PROFILE | 不支持 | 中 | 使用 OceanBase 租户参数替代 |
| 表空间 | 不适用 | 低 | 等价于 OceanBase 资源池 |

---

## 四、目标端资源配置建议

### 4.1 资源估算模型

```
CPU 估算：
  CPU 核数 = 源端 Oracle CPU 核数 × 0.8（分布式压缩比） + 增量预留 20%
  建议：源端 16C → 目标端 12-16C

内存估算：
  内存 = 源端数据量(GB) × 0.3（MemStore 比例） + 系统预留 4GB + PL/SQL 缓存预留 2GB
  建议：源端 500GB 数据 → 目标端 156GB 内存

磁盘估算：
  磁盘 = 源端数据量(GB) × 3（三副本） + 日志预留 20% + 临时空间 20%
  建议：源端 500GB 数据 → 目标端 2100GB 磁盘
```

### 4.2 租户规格建议模板

```sql
-- 创建资源规格（示例）
CREATE RESOURCE UNIT ${unit_name}
    MAX_CPU = ${cpu},
    MIN_CPU = ${cpu} * 0.5,
    MEMORY_SIZE = '${mem}G',
    MAX_IOPS = ${iops},
    MIN_IOPS = ${iops} * 0.5,
    LOG_DISK_SIZE = '${log_disk}G';

-- 创建资源池
CREATE RESOURCE POOL ${pool_name}
    UNIT = '${unit_name}',
    UNIT_NUM = ${unit_num},
    ZONE_LIST = ('${zone1}', '${zone2}', '${zone3}');

-- 创建 Oracle 兼容租户
CREATE TENANT ${tenant_name}
    RESOURCE_POOL_LIST = ('${pool_name}'),
    CHARSET = 'utf8mb4',
    PRIMARY_ZONE = '${primary_zone}',
    COMMENT = 'Oracle 迁移目标租户';
```

---

## 五、迁移方案设计

### 5.1 迁移工具选型对比

| 工具 | 全量迁移 | 增量同步 | 数据校验 | 适用场景 |
|------|---------|---------|---------|---------|
| OMS（OceanBase 迁移服务） | 支持 | 支持 | 支持 | 推荐，全托管，支持结构+全量+增量+校验+反向同步 |
| OBLoader | 支持 | 不支持 | 不支持 | 仅全量迁移，适合离线迁移 |
| OGG（Oracle GoldenGate） | 支持 | 支持 | 不支持 | 传统方案，需额外配置 |
| DataX | 支持 | 不支持 | 不支持 | 开源 ETL，全量同步 |
| expdp/impdp | 支持 | 不支持 | 不支持 | Oracle 传统方式，需手动处理 |

### 5.2 迁移步骤规划（OMS 方案）

```
阶段1: 迁移前准备（预计 3-5 天）
    ├── 源端环境检查（归档日志、补充日志、LogMiner/OGG）
    ├── 目标端环境准备（租户创建、资源规格、网络打通）
    ├── 迁移账号授权（源端 SELECT/LOG_READER 权限，目标端 DDL/DML 权限）
    ├── 兼容性评估与问题修复（无主键表加主键、不兼容对象改造）
    ├── PL/SQL 对象改造（包/函数/过程/类型 改写）
    └── 序列值校对（记录当前序列值，迁移后修正）

阶段2: 结构迁移
    ├── OMS 结构迁移任务（表结构、索引、约束）
    ├── 手动迁移不支持自动迁移的对象（物化视图/类型/DBLink/目录）
    ├── 序列创建（从当前值 + 安全余量开始）
    └── 目标端对象验证

阶段3: 全量数据迁移
    ├── OMS 全量迁移任务（分批并行、大表拆分）
    ├── 大表策略：按分区迁移 / 按主键范围分批
    ├── LOB 大字段单独通道迁移
    ├── 迁移进度监控（行数、数据量、速率）
    └── 全量校验（行数校验、数据抽样校验）

阶段4: PL 对象迁移
    ├── 包/包体迁移（自动迁移 + 手动改写）
    ├── 存储过程/函数迁移
    ├── 触发器迁移
    ├── PL 对象编译验证
    └── 功能测试（冒烟测试）

阶段5: 增量同步
    ├── OMS 增量同步任务（LogMiner/OGG 实时解析）
    ├── 增量延迟监控（正常 < 5s）
    └── 持续增量校验

阶段6: 切换
    ├── 源端停写（业务停服或设置为只读）
    ├── 等待增量延迟归零
    ├── 最终数据校验
    ├── 序列值最终校对
    ├── 切换数据源连接 → 目标端 OceanBase
    ├── 业务验证（冒烟测试 + 核心业务回归）
    └── 反向增量同步（OMS 反向同步，用于回退准备）

阶段7: 回退方案（如需要）
    ├── 目标端停写
    ├── OMS 反向增量回写源端
    ├── 切换数据源连接 → 源端 Oracle
    └── 业务验证
```

### 5.3 大表与 LOB 迁移策略

| 策略 | 说明 | 适用场景 |
|------|------|---------|
| 按分区迁移 | 按 Oracle 分区逐个迁移 | 分区表 |
| 按主键范围分批 | 按主键 ID 范围分段迁移 | 无分区但有大表 |
| 按日期范围分批 | 按时间列分段迁移 | 有时间列的大表 |
| 并行通道 | 多表并行 / 单表多分片并行 | 多表或大表 |
| LOB 专有通道 | LOB 数据单独迁移通道 | 包含大量 LOB 的表 |
| 限速 | 控制迁移速率避免影响源端 | 源端负载高 |
| 无主键表处理 | 添加 ROWID 隐藏列 / 按 ROWID 分批 | 历史遗留无主键表 |

### 5.4 PL 对象迁移策略

| 对象类型 | 迁移方式 | 注意事项 |
|----------|---------|---------|
| 包/包体 | OMS 自动迁移 | 编译失败需手动改写，注意 Oracle 特有内置包依赖 |
| 存储过程 | OMS 自动迁移 | 注意自治事务、动态 SQL 限制 |
| 函数 | OMS 自动迁移 | 注意管道函数、分析函数限制 |
| 触发器 | OMS 自动迁移 | 注意复合触发器、INSTEAD OF 触发器限制 |
| 类型/类型体 | 手动迁移 | 嵌套表/VARRAY 需改造 |
| 序列 | OMS 自动迁移 | 迁移后需校对当前值 |
| 同义词 | OMS 自动迁移 | 基本兼容 |
| DBLink | 手动迁移 | 需验证目标端 DBLink 支持 |
| 物化视图 | 手动迁移 | 刷新方式可能不同 |

### 5.5 数据校验方案

| 校验方式 | 精度 | 性能影响 | 说明 |
|----------|------|---------|------|
| 行数校验 | 低 | 极小 | 快速比对表行数 |
| 主键校验 | 中 | 小 | 按主键范围抽样比对 |
| 全量校验 | 高 | 中 | OMS 全量校验，逐行比对 |
| 增量校验 | 高 | 小 | 持续校验增量数据 |
| 业务校验 | 最高 | 中 | 业务指标对比（订单数、金额合计等） |
| 序列值校验 | 高 | 极小 | 确认序列当前值是否正确 |

---

## 六、风险评估

### 6.1 风险矩阵

| 风险类别 | 风险项 | 等级 | 影响 | 应对措施 |
|----------|--------|------|------|---------|
| 兼容性 | 高级队列（AQ） | 高 | 依赖 AQ 的业务不可用 | 提前识别，改用消息队列中间件 |
| 兼容性 | 索引组织表（IOT） | 高 | 性能退化、存储结构变化 | 改造为堆表 + 索引 |
| 兼容性 | 外部表 | 高 | 依赖外部表的功能不可用 | 改造为数据导入 |
| 兼容性 | Java 存储过程 | 高 | 依赖 Java 的逻辑不可用 | 改写为 PL/SQL 或外部实现 |
| 兼容性 | UTL_HTTP/UTL_SMTP | 高 | 网络调用不可用 | 改用外部服务 |
| 兼容性 | XMLTYPE | 中 | XML 处理需改造 | 迁移为 CLOB，XML 函数需改写 |
| 兼容性 | 嵌套表/VARRAY | 中 | 集合类型需改造 | 改造为关联表 |
| 兼容性 | PL/SQL 包依赖 | 中 | 部分包需改写 | 逐一评估改写工作量 |
| 性能 | 大表迁移耗时长 | 中 | 超出迁移窗口 | 分批并行、限速、提前演练 |
| 性能 | 增量延迟大 | 中 | 切换窗口延长 | 优化源端 LogMiner/OGG 配置 |
| 数据 | 无主键表数据一致性 | 高 | 增量同步时数据可能不一致 | 给无主键表添加主键或唯一键 |
| 数据 | 序列值跳号 | 中 | 序列值不连续 | 设置 CACHE + 安全余量 |
| 数据 | 字符集转换乱码 | 中 | 部分字符显示异常 | 统一使用 UTF8/AL32UTF8 |
| 业务 | 停机窗口不足 | 高 | 业务中断时间过长 | 精确评估耗时、制定回退方案 |
| 业务 | 切换后性能退化 | 中 | 业务响应变慢 | 提前进行性能测试、优化 SQL |
| 业务 | PL/SQL 回归测试不充分 | 高 | 业务逻辑异常 | 建立完整的 PL/SQL 测试用例 |

### 6.2 迁移前检查清单

```text
源端 Oracle 检查:
[ ] 归档日志模式（ARCHIVELOG）
[ ] 补充日志已开启（SUPPLEMENTAL LOG DATA）
[ ] 所有表有主键或唯一键
[ ] 无 IOT（索引组织表）
[ ] 无外部表依赖
[ ] 无高级队列（AQ）依赖
[ ] 无 Java 存储过程
[ ] 字符集为 AL32UTF8 / UTF8
[ ] 用户权限已梳理（需迁移的 Schema）
[ ] DBLink 已梳理（目标端是否支持）
[ ] 物化视图已梳理（刷新方式评估）
[ ] 序列当前值已记录

目标端 OceanBase 检查:
[ ] Oracle 兼容租户已创建
[ ] 资源规格充足（CPU/内存/磁盘）
[ ] 网络连通（源端 → 目标端各 OBServer）
[ ] 迁移账号已授权
[ ] 目标端无同名 Schema/对象冲突

迁移工具检查:
[ ] OMS 已部署，版本 ≥ 4.x
[ ] OMS 与源端/目标端网络连通
[ ] 迁移链路已配置并测试通过
[ ] LogMiner / OGG 配置已确认
```

---

## 七、迁移方案输出模板

```text
# OceanBase Oracle 租户迁移方案

## 1. 迁移概述
- 源端：{source_type} {source_host} Oracle {source_version}
- 目标端：OceanBase {target_version} Oracle 租户 {target_tenant}
- Schema：{schema_count} 个 Schema，{table_count} 张表
- 数据量：{total_size_gb} GB，{total_rows} 行
- 迁移工具：{migration_tool}
- 预计迁移窗口：全量 {full_hours} 小时 + 增量同步 {incremental_hours} 小时 + 切换 {cutover_minutes} 分钟

## 2. 源端信息汇总
| 项目 | 数值 |
|------|------|
| Schema 数 | {schema_count} |
| 表数量 | {table_count} |
| 总数据量 | {total_size_gb} GB |
| 总行数 | {total_rows} |
| 视图数 | {view_count} |
| 物化视图数 | {mview_count} |
| 存储过程数 | {proc_count} |
| 函数数 | {func_count} |
| 包数 | {pkg_count} |
| 触发器数 | {trigger_count} |
| 序列数 | {seq_count} |
| 同义词数 | {synonym_count} |
| DBLink 数 | {dblink_count} |
| 自定义类型数 | {type_count} |
| 无主键表数 | {no_pk_count} |
| 分区表数 | {partition_table_count} |
| LOB 表数 | {lob_table_count} |

## 3. PL/SQL 对象分布
| 对象类型 | 数量 | 预计自动迁移 | 需手动改写 |
|----------|------|-------------|-----------|
| 包/包体 | {pkg_count} | {auto_pkg} | {manual_pkg} |
| 存储过程 | {proc_count} | {auto_proc} | {manual_proc} |
| 函数 | {func_count} | {auto_func} | {manual_func} |
| 触发器 | {trigger_count} | {auto_trig} | {manual_trig} |
| 类型 | {type_count} | {auto_type} | {manual_type} |

## 4. 兼容性评估结果
| 检查项 | 状态 | 风险等级 | 说明 |
|--------|------|---------|------|
| 数据类型兼容性 | {result} | {risk} | {detail} |
| SQL 语法兼容性 | {result} | {risk} | {detail} |
| PL/SQL 兼容性 | {result} | {risk} | {detail} |
| 视图兼容性 | {result} | {risk} | {detail} |
| 物化视图兼容性 | {result} | {risk} | {detail} |
| 触发器兼容性 | {result} | {risk} | {detail} |
| 序列兼容性 | {result} | {risk} | {detail} |
| 同义词兼容性 | {result} | {risk} | {detail} |
| DBLink 兼容性 | {result} | {risk} | {detail} |
| 字符集兼容性 | {result} | {risk} | {detail} |

不兼容项清单：
{incompatible_list}

PL/SQL 改写工作量评估：
{plsql_rewrite_estimate}

## 5. 目标端资源配置
- CPU：{cpu} 核
- 内存：{memory} GB
- 磁盘：{disk} GB
- 租户规格：{unit_config}
- 副本数：{replica_count}

## 6. 迁移步骤
{phase_details}

## 7. 切换方案
- 停机窗口：{window}
- 切换步骤：{cutover_steps}
- 回退方案：{rollback_steps}

## 8. 风险与应对
{risk_table}

## 9. 大表与 LOB 处理方案
| 表名 | 数据量 | 迁移策略 | 预计耗时 |
|------|--------|---------|---------|
{large_table_plan}

## 10. 数据校验方案
{verification_plan}
```

---

## 八、异常处理
- 源端连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 目标端连接失败时，提示检查网络和租户状态。
- 源端部分视图因权限不足无法查询时，标记该维度异常后继续其余采集。
- 视图不存在时，提示确认版本兼容性（需 OceanBase 4.x Oracle 租户）。
- 源端 Oracle 版本过低（< 11gR2）时，提示部分视图可能不可用。
- 本技能仅做只读查询与方案设计，不执行任何 DDL/DML，单次执行耗时 ≤10s，无第三方依赖、无常驻逻辑。

## 九、输出格式
- 结构化输出迁移方案，包含：
  - 源端信息汇总（Schema/表/数据量/对象统计）
  - PL/SQL 对象分布与改写工作量评估
  - 兼容性评估结果（按对象类型分级：ok/warning/critical）
  - 不兼容项明细与改造建议
  - 目标端资源配置建议
  - 迁移步骤规划（含时间窗口估算）
  - 切换与回退方案
  - 风险评估与应对措施
  - 迁移前检查清单
- 标注租户模式为 Oracle 租户及评估时间