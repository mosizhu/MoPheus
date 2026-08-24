---
name: "db-oceanbase-plan-migration-mysql"
description: "OceanBase MySQL 租户迁移方案技能。核心能力：迁移兼容性评估（SQL 语法/数据类型/对象/函数/字符集）、源端信息采集（schema/数据量/对象清单）、迁移方案设计（全量+增量/数据校验/回滚）、迁移风险评估、迁移步骤规划（停机窗口/切换策略/回退方案）。适用场景：MySQL → OceanBase MySQL 租户迁移评估与方案设计、RDS/自建 MySQL 迁移至 OceanBase、迁移可行性分析、迁移成本与周期评估。功能限制：本技能仅做迁移方案设计与评估，不执行实际数据迁移操作、不创建目标对象、不启动迁移任务。"
version: "v1.0.0"
tags: db-query
params:
  - name: "source_host"
    type: "string"
    required: true
    default: ""
    desc: "源端 MySQL 实例地址（host:port）"
  - name: "target_host"
    type: "string"
    required: true
    default: ""
    desc: "目标 OceanBase 实例地址（host:port）"
  - name: "source_db_name"
    type: "string"
    required: false
    default: ""
    desc: "源端数据库名（可选，不填则评估所有业务库）"
  - name: "target_tenant_name"
    type: "string"
    required: false
    default: ""
    desc: "目标 OceanBase MySQL 租户名（可选）"
  - name: "migration_tool"
    type: "string"
    required: false
    default: "oms"
    desc: "迁移工具选择：oms（OMS 迁移服务）/ obloader（OBLoader）/ dts（DTS）"
  - name: "assessment_depth"
    type: "string"
    required: false
    default: "full"
    desc: "评估深度：quick（快速评估）/ full（完整评估，含对象级兼容性）"
support_db: oceanbase-4.x-mysql
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase MySQL 租户迁移方案

本技能为只读评估与方案设计技能，基于源端 MySQL 和目标端 OceanBase MySQL 租户进行迁移兼容性评估、方案规划与风险分析，产出结构化迁移方案（不执行任何实际迁移操作）。仅适用于 MySQL 租户模式。

---

## 核心能力
- 源端信息采集：数据库清单、表结构、数据量、索引、视图、存储过程/函数、触发器、事件
- 迁移兼容性评估：SQL 语法兼容性、数据类型映射、字符集/排序规则、对象兼容性（视图/存储过程/函数/触发器/分区表）
- 目标端资源配置建议：CPU、内存、磁盘容量估算、租户规格建议
- 迁移方案设计：全量迁移 + 增量同步策略、数据校验方案、切换与回滚方案
- 迁移风险评估：兼容性风险、性能风险、数据一致性风险、业务中断风险
- 迁移步骤规划：迁移前准备、全量迁移、增量同步、数据校验、切换、回退

## 适用场景
- MySQL（RDS/自建/云上）迁移至 OceanBase MySQL 租户的前期评估与方案设计
- 迁移可行性分析（兼容性、性能、成本）
- 迁移步骤与时间窗口规划
- 迁移风险评估与应对策略制定
- 迁移工具选型（OMS / OBLoader / DTS）

## 功能限制 / 安全边界
- 不执行实际数据迁移操作（不启动 OMS 任务、不执行 mysqldump/obloader）
- 不创建目标端数据库对象（不执行 CREATE TABLE / CREATE INDEX 等 DDL）
- 不修改源端或目标端配置
- 不执行数据校验（不进行数据比对）
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 MySQL → OceanBase MySQL 租户迁移场景，Oracle 租户请使用 `db-oceanbase-plan-migration-oracle`

---

## 一、推理框架：迁移方案设计链

```
用户提出 MySQL → OceanBase MySQL 租户迁移需求
    |
    v
[1] 源端信息采集
    | 获取数据库清单、表清单、数据量、对象清单
    | 获取表结构（DDL）、索引、视图、存储过程、函数、触发器、事件
    v
[2] 兼容性评估
    | SQL 语法兼容性检查（SELECT/INSERT/UPDATE/DELETE/DDL）
    | 数据类型映射（OceanBase MySQL 模式兼容的 MySQL 数据类型）
    | 字符集/排序规则兼容性
    | 对象兼容性：视图/存储过程/函数/触发器/分区表
    v
[3] 目标端资源规划
    | 基于源端数据量估算目标端所需 CPU、内存、磁盘
    | 租户规格建议（unit_num / unit_config）
    | 表分组与分区策略建议
    v
[4] 迁移方案设计
    | 迁移工具选型（OMS / OBLoader / DTS）
    | 全量迁移策略（并行度、分批策略、大表处理）
    | 增量同步策略（binlog/DTS/OMS 实时同步）
    | 数据校验方案（行数校验 / 全量校验 / 抽样校验）
    | 切换策略（停写→数据补齐→校验→切换→回退窗口）
    v
[5] 风险评估
    | 兼容性风险（不支持的功能、语法差异）
    | 性能风险（大表迁移耗时、增量延迟）
    | 数据一致性风险（校验偏差、丢失）
    | 业务中断风险（停机窗口不足）
    v
[6] 产出迁移方案文档
```

---

## 二、核心采集视图与 SQL

### 2.1 源端 MySQL 信息采集

#### 数据库清单

```sql
SELECT
    SCHEMA_NAME,
    DEFAULT_CHARACTER_SET_NAME,
    DEFAULT_COLLATION_NAME
FROM INFORMATION_SCHEMA.SCHEMATA
WHERE SCHEMA_NAME NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
ORDER BY SCHEMA_NAME;
```

#### 表清单与数据量

```sql
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    TABLE_TYPE,
    ENGINE,
    TABLE_ROWS,
    ROUND(DATA_LENGTH / 1024 / 1024, 2) AS data_mb,
    ROUND(INDEX_LENGTH / 1024 / 1024, 2) AS index_mb,
    ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024, 2) AS total_mb,
    TABLE_COLLATION,
    TABLE_COMMENT,
    CREATE_TIME,
    UPDATE_TIME
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
  AND TABLE_TYPE = 'BASE TABLE'
ORDER BY (DATA_LENGTH + INDEX_LENGTH) DESC;
```

#### 表结构 DDL

```sql
SHOW CREATE TABLE `${source_db_name}`.`${table_name}`;
```

#### 索引信息

```sql
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    INDEX_NAME,
    INDEX_TYPE,
    GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) AS index_columns,
    NON_UNIQUE,
    CARDINALITY
FROM INFORMATION_SCHEMA.STATISTICS
WHERE TABLE_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
GROUP BY TABLE_SCHEMA, TABLE_NAME, INDEX_NAME, INDEX_TYPE, NON_UNIQUE, CARDINALITY
ORDER BY TABLE_SCHEMA, TABLE_NAME, INDEX_NAME;
```

#### 视图清单

```sql
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    VIEW_DEFINITION,
    CHECK_OPTION,
    IS_UPDATABLE,
    SECURITY_TYPE
FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
ORDER BY TABLE_SCHEMA, TABLE_NAME;
```

#### 存储过程与函数

```sql
SELECT
    ROUTINE_SCHEMA,
    ROUTINE_NAME,
    ROUTINE_TYPE,
    DATA_TYPE AS RETURNS_TYPE,
    SQL_DATA_ACCESS,
    IS_DETERMINISTIC,
    SECURITY_TYPE,
    CREATED,
    LAST_ALTERED
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
ORDER BY ROUTINE_SCHEMA, ROUTINE_TYPE, ROUTINE_NAME;
```

#### 触发器清单

```sql
SELECT
    TRIGGER_SCHEMA,
    TRIGGER_NAME,
    EVENT_MANIPULATION,
    EVENT_OBJECT_SCHEMA,
    EVENT_OBJECT_TABLE,
    ACTION_TIMING,
    ACTION_STATEMENT,
    CREATED
FROM INFORMATION_SCHEMA.TRIGGERS
WHERE TRIGGER_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
ORDER BY TRIGGER_SCHEMA, EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION;
```

#### 事件（定时任务）

```sql
SELECT
    EVENT_SCHEMA,
    EVENT_NAME,
    EVENT_TYPE,
    STATUS,
    INTERVAL_VALUE,
    INTERVAL_FIELD,
    STARTS,
    ENDS,
    ON_COMPLETION,
    EVENT_DEFINITION,
    CREATED,
    LAST_ALTERED
FROM INFORMATION_SCHEMA.EVENTS
WHERE EVENT_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
ORDER BY EVENT_SCHEMA, EVENT_NAME;
```

#### 字符集与排序规则

```sql
-- 全局字符集
SHOW VARIABLES LIKE 'character_set_server';
SHOW VARIABLES LIKE 'collation_server';

-- 各库字符集分布
SELECT
    DEFAULT_CHARACTER_SET_NAME,
    DEFAULT_COLLATION_NAME,
    COUNT(*) AS schema_count
FROM INFORMATION_SCHEMA.SCHEMATA
WHERE SCHEMA_NAME NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
GROUP BY DEFAULT_CHARACTER_SET_NAME, DEFAULT_COLLATION_NAME;

-- 各表排序规则
SELECT
    TABLE_SCHEMA,
    TABLE_COLLATION,
    COUNT(*) AS table_count
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
  AND TABLE_TYPE = 'BASE TABLE'
  AND TABLE_COLLATION IS NOT NULL
GROUP BY TABLE_SCHEMA, TABLE_COLLATION
ORDER BY table_count DESC;
```

#### 无主键表检查

```sql
SELECT
    t.TABLE_SCHEMA,
    t.TABLE_NAME,
    t.ENGINE,
    ROUND((t.DATA_LENGTH + t.INDEX_LENGTH) / 1024 / 1024, 2) AS total_mb
FROM INFORMATION_SCHEMA.TABLES t
LEFT JOIN INFORMATION_SCHEMA.TABLE_CONSTRAINTS c
    ON t.TABLE_SCHEMA = c.TABLE_SCHEMA
    AND t.TABLE_NAME = c.TABLE_NAME
    AND c.CONSTRAINT_TYPE = 'PRIMARY KEY'
WHERE t.TABLE_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
  AND t.TABLE_TYPE = 'BASE TABLE'
  AND c.CONSTRAINT_NAME IS NULL
ORDER BY (t.DATA_LENGTH + t.INDEX_LENGTH) DESC;
```

#### 外键约束

```sql
SELECT
    CONSTRAINT_SCHEMA,
    TABLE_NAME,
    CONSTRAINT_NAME,
    UNIQUE_CONSTRAINT_SCHEMA,
    REFERENCED_TABLE_NAME,
    DELETE_RULE,
    UPDATE_RULE
FROM INFORMATION_SCHEMA.REFERENTIAL_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
ORDER BY CONSTRAINT_SCHEMA, TABLE_NAME;
```

#### 分区表

```sql
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    PARTITION_METHOD,
    SUBPARTITION_METHOD,
    PARTITION_EXPRESSION,
    SUBPARTITION_EXPRESSION,
    COUNT(*) AS partition_count
FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
  AND PARTITION_NAME IS NOT NULL
GROUP BY TABLE_SCHEMA, TABLE_NAME, PARTITION_METHOD, SUBPARTITION_METHOD,
         PARTITION_EXPRESSION, SUBPARTITION_EXPRESSION
ORDER BY TABLE_SCHEMA, TABLE_NAME;
```

#### 大表 TOP N

```sql
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    TABLE_ROWS,
    ROUND(DATA_LENGTH / 1024 / 1024 / 1024, 2) AS data_gb,
    ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024 / 1024, 2) AS total_gb
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
  AND TABLE_TYPE = 'BASE TABLE'
ORDER BY (DATA_LENGTH + INDEX_LENGTH) DESC
LIMIT ${top_n};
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
FROM oceanbase.DBA_OB_TENANTS
WHERE TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND COMPATIBILITY_MODE = 'MYSQL'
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
FROM oceanbase.GV$OB_UNITS u
JOIN oceanbase.DBA_OB_TENANTS t ON u.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
ORDER BY t.TENANT_NAME, u.ZONE;
```

#### 已存在对象检查（避免冲突）

```sql
SELECT
    TABLE_SCHEMA,
    COUNT(*) AS table_count,
    SUM(ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024, 2)) AS total_mb
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('oceanbase', 'mysql', 'information_schema')
  AND TABLE_TYPE = 'BASE TABLE'
GROUP BY TABLE_SCHEMA
ORDER BY total_mb DESC;
```

---

## 三、迁移兼容性评估

### 3.1 数据类型兼容性映射

| MySQL 数据类型 | OceanBase MySQL 模式 | 兼容性 | 备注 |
|---------------|---------------------|--------|------|
| TINYINT | TINYINT | 完全兼容 | — |
| SMALLINT | SMALLINT | 完全兼容 | — |
| MEDIUMINT | MEDIUMINT | 完全兼容 | — |
| INT / INTEGER | INT / INTEGER | 完全兼容 | — |
| BIGINT | BIGINT | 完全兼容 | — |
| FLOAT | FLOAT | 完全兼容 | — |
| DOUBLE | DOUBLE | 完全兼容 | — |
| DECIMAL(M,D) | DECIMAL(M,D) | 完全兼容 | 注意精度上限 |
| CHAR(N) | CHAR(N) | 完全兼容 | N≤256 |
| VARCHAR(N) | VARCHAR(N) | 完全兼容 | N≤262144 |
| TINYTEXT | TINYTEXT | 完全兼容 | — |
| TEXT | TEXT | 完全兼容 | — |
| MEDIUMTEXT | MEDIUMTEXT | 完全兼容 | — |
| LONGTEXT | LONGTEXT | 完全兼容 | — |
| BINARY(N) | BINARY(N) | 完全兼容 | — |
| VARBINARY(N) | VARBINARY(N) | 完全兼容 | — |
| BLOB | BLOB | 完全兼容 | — |
| DATE | DATE | 完全兼容 | — |
| DATETIME | DATETIME | 完全兼容 | 注意精度（0-6） |
| TIMESTAMP | TIMESTAMP | 完全兼容 | 注意时区行为 |
| TIME | TIME | 完全兼容 | — |
| YEAR | YEAR | 完全兼容 | — |
| ENUM | ENUM | 完全兼容 | — |
| SET | SET | 完全兼容 | — |
| JSON | JSON | 完全兼容 | 4.x 支持 |
| GEOMETRY | — | 不支持 | OceanBase 不支持空间数据类型 |
| BIT | BIT | 部分兼容 | 注意 BIT 长度 |

### 3.2 SQL 语法兼容性检查要点

| 语法类别 | 检查项 | 风险等级 |
|----------|--------|---------|
| DDL | CREATE TABLE ... LIKE | 中（4.x 部分支持） |
| DDL | ALTER TABLE ... ALGORITHM=INPLACE | 低（语法兼容，但行为可能不同） |
| DML | REPLACE INTO | 低（完全兼容） |
| DML | INSERT ... ON DUPLICATE KEY UPDATE | 低（完全兼容） |
| DML | LOAD DATA INFILE | 中（需确认路径权限） |
| 查询 | SELECT ... FOR UPDATE | 低（完全兼容） |
| 查询 | SELECT ... INTO OUTFILE | 中（需确认路径权限） |
| 函数 | 用户自定义函数（UDF） | 高（C/C++ 插件不兼容） |
| 分区 | 按日期/时间分区函数差异 | 中（需逐一验证） |
| 字符集 | utf8mb4 | 低（完全兼容） |
| 引擎 | MyISAM → OceanBase | 中（部分特性不同，如全文索引） |

### 3.3 对象兼容性评估矩阵

| 对象类型 | 兼容性 | 风险 | 迁移建议 |
|----------|--------|------|---------|
| 表结构 | 高 | 低 | 直接迁移，注意无主键表 |
| 主键/唯一键 | 高 | 低 | 直接迁移 |
| 普通索引 | 高 | 低 | 直接迁移 |
| 全文索引 | 低 | 高 | OceanBase 不支持 MySQL 全文索引 |
| 空间索引 | 不支持 | 高 | 无法迁移 |
| 视图 | 中 | 中 | 需逐一验证 SQL 语法兼容性 |
| 存储过程 | 中 | 中 | 注意 MySQL 特有语法 |
| 函数 | 中 | 中 | 注意内置函数差异 |
| 触发器 | 中 | 高 | 需逐一验证，注意 NEW/OLD 引用 |
| 事件 | 中 | 中 | 需确认调度兼容性 |
| 外键 | 中 | 中 | OceanBase 支持外键但行为有差异 |
| 分区表 | 中 | 中 | 分区策略需对照评估 |

---

## 四、目标端资源配置建议

### 4.1 资源估算模型

```
CPU 估算：
  CPU 核数 = 源端 MySQL CPU 核数 × 0.8（压缩比） + 增量预留 20%
  建议：源端 8C → 目标端 6-8C

内存估算：
  内存 = 源端数据量(GB) × 0.3（MemStore 比例） + 系统预留 4GB
  建议：源端 100GB 数据 → 目标端 34GB 内存

磁盘估算：
  磁盘 = 源端数据量(GB) × 3（三副本） + 日志预留 20% + 临时空间 20%
  建议：源端 100GB 数据 → 目标端 420GB 磁盘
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

-- 创建租户
CREATE TENANT ${tenant_name}
    RESOURCE_POOL_LIST = ('${pool_name}'),
    CHARSET = 'utf8mb4',
    COLLATE = 'utf8mb4_general_ci',
    PRIMARY_ZONE = '${primary_zone}',
    COMMENT = '迁移目标租户';
```

---

## 五、迁移方案设计

### 5.1 迁移工具选型对比

| 工具 | 全量迁移 | 增量同步 | 数据校验 | 适用场景 |
|------|---------|---------|---------|---------|
| OMS（OceanBase 迁移服务） | 支持 | 支持 | 支持 | 推荐，全托管，支持结构迁移+全量+增量+校验+反向同步 |
| OBLoader | 支持 | 不支持 | 不支持 | 仅全量迁移，适合离线迁移 |
| DataX | 支持 | 不支持 | 不支持 | 开源 ETL，全量同步 |
| Canal | 不支持 | 支持 | 不支持 | 仅增量同步，需配合全量工具 |
| mysqldump + source | 支持 | 不支持 | 不支持 | 小数据量场景 |

### 5.2 迁移步骤规划（OMS 方案）

```
阶段1: 迁移前准备（预计 1-2 天）
    ├── 源端环境检查（binlog 格式 ROW、binlog 保留时长、server_id）
    ├── 目标端环境准备（租户创建、资源规格、网络打通）
    ├── 迁移账号授权（源端 SELECT/REPLICATION 权限，目标端 DDL/DML 权限）
    └── 兼容性评估与问题修复（无主键表加主键、不兼容对象改造）

阶段2: 结构迁移
    ├── OMS 结构迁移任务（表结构、索引、视图）
    ├── 手动迁移不支持自动迁移的对象（存储过程/函数/触发器）
    └── 目标端对象验证

阶段3: 全量数据迁移
    ├── OMS 全量迁移任务（分批并行、大表拆分）
    ├── 迁移进度监控（行数、数据量、速率）
    └── 全量校验（行数校验、数据抽样校验）

阶段4: 增量同步
    ├── OMS 增量同步任务（binlog 实时解析）
    ├── 增量延迟监控（正常 < 5s）
    └── 持续增量校验

阶段5: 切换
    ├── 源端停写（业务停服或设置为只读）
    ├── 等待增量延迟归零
    ├── 最终数据校验
    ├── 切换数据源连接 → 目标端 OceanBase
    ├── 业务验证
    └── 反向增量同步（OMS 反向同步，用于回退准备）

阶段6: 回退方案（如需要）
    ├── 目标端停写
    ├── OMS 反向增量回写源端
    ├── 切换数据源连接 → 源端 MySQL
    └── 业务验证
```

### 5.3 大表迁移策略

| 策略 | 说明 | 适用场景 |
|------|------|---------|
| 按主键范围分批 | 按主键 ID 范围分段迁移 | 自增主键表 |
| 按时间范围分批 | 按时间列分段迁移 | 有时间列的大表 |
| 并行通道 | 多表并行 / 单表多分片并行 | 多表或大表 |
| 限速 | 控制迁移速率避免影响源端 | 源端负载高 |
| 无主键表处理 | 添加隐藏主键 / 按 rowid 分批 | 历史遗留无主键表 |

### 5.4 数据校验方案

| 校验方式 | 精度 | 性能影响 | 说明 |
|----------|------|---------|------|
| 行数校验 | 低 | 极小 | 快速比对表行数 |
| 主键校验 | 中 | 小 | 按主键范围抽样比对 |
| 全量校验 | 高 | 中 | OMS 全量校验，逐行比对 |
| 增量校验 | 高 | 小 | 持续校验增量数据 |
| 业务校验 | 最高 | 中 | 业务指标对比（订单数、金额合计等） |

---

## 六、风险评估

### 6.1 风险矩阵

| 风险类别 | 风险项 | 等级 | 影响 | 应对措施 |
|----------|--------|------|------|---------|
| 兼容性 | 空间数据类型（GEOMETRY） | 高 | 含空间数据的表无法迁移 | 提前识别，评估业务影响 |
| 兼容性 | 全文索引 | 中 | 依赖全文检索的功能不可用 | 改用 Elasticsearch 等外部方案 |
| 兼容性 | UDF 自定义函数 | 高 | 业务逻辑依赖的函数不可用 | 改造为存储过程或应用层实现 |
| 兼容性 | 存储过程/触发器语法差异 | 中 | 部分对象需手动改写 | 提前评估改写工作量 |
| 性能 | 大表迁移耗时长 | 中 | 超出迁移窗口 | 分批并行、限速、提前演练 |
| 性能 | 增量延迟大 | 中 | 切换窗口延长 | 优化源端 binlog 解析、增加并行度 |
| 数据 | 无主键表数据一致性 | 高 | 增量同步时数据可能不一致 | 给无主键表添加主键或唯一键 |
| 数据 | 字符集转换乱码 | 中 | 部分字符显示异常 | 统一使用 utf8mb4 |
| 业务 | 停机窗口不足 | 高 | 业务中断时间过长 | 精确评估耗时、制定回退方案 |
| 业务 | 切换后性能退化 | 中 | 业务响应变慢 | 提前进行性能测试、优化 SQL |

### 6.2 迁移前检查清单

```text
源端检查:
[ ] binlog_format = ROW
[ ] binlog_row_image = FULL
[ ] log_bin = ON
[ ] server_id 已配置且唯一
[ ] 所有表有主键或唯一键
[ ] 无 GEOMETRY 类型字段
[ ] 字符集统一为 utf8mb4
[ ] 用户权限已梳理（需迁移的账号）

目标端检查:
[ ] 租户已创建，字符集 utf8mb4
[ ] 资源规格充足（CPU/内存/磁盘）
[ ] 网络连通（源端 → 目标端各 OBServer）
[ ] 迁移账号已授权
[ ] 目标端无同名数据库/表冲突

迁移工具检查:
[ ] OMS 已部署，版本 ≥ 4.x
[ ] OMS 与源端/目标端网络连通
[ ] 迁移链路已配置并测试通过
```

---

## 七、迁移方案输出模板

```text
# OceanBase MySQL 租户迁移方案

## 1. 迁移概述
- 源端：{source_type} {source_host} MySQL {source_version}
- 目标端：OceanBase {target_version} MySQL 租户 {target_tenant}
- 数据库：{db_count} 个库，{table_count} 张表
- 数据量：{total_size_gb} GB，{total_rows} 行
- 迁移工具：{migration_tool}
- 预计迁移窗口：{estimated_window}

## 2. 源端信息汇总
| 项目 | 数值 |
|------|------|
| 数据库数 | {db_count} |
| 表数量 | {table_count} |
| 总数据量 | {total_size_gb} GB |
| 总行数 | {total_rows} |
| 视图数 | {view_count} |
| 存储过程数 | {proc_count} |
| 函数数 | {func_count} |
| 触发器数 | {trigger_count} |
| 事件数 | {event_count} |
| 外键数 | {fk_count} |
| 无主键表数 | {no_pk_count} |
| 分区表数 | {partition_table_count} |

## 3. 兼容性评估结果
| 检查项 | 状态 | 风险等级 | 说明 |
|--------|------|---------|------|
| 数据类型兼容性 | {result} | {risk} | {detail} |
| SQL 语法兼容性 | {result} | {risk} | {detail} |
| 视图兼容性 | {result} | {risk} | {detail} |
| 存储过程兼容性 | {result} | {risk} | {detail} |
| 触发器兼容性 | {result} | {risk} | {detail} |
| 字符集兼容性 | {result} | {risk} | {detail} |

不兼容项清单：
{incompatible_list}

## 4. 目标端资源配置
- CPU：{cpu} 核
- 内存：{memory} GB
- 磁盘：{disk} GB
- 租户规格：{unit_config}
- 副本数：{replica_count}

## 5. 迁移步骤
{phase_details}

## 6. 切换方案
- 停机窗口：{window}
- 切换步骤：{cutover_steps}
- 回退方案：{rollback_steps}

## 7. 风险与应对
{risk_table}

## 8. 大表处理方案
| 表名 | 数据量 | 迁移策略 | 预计耗时 |
|------|--------|---------|---------|
{large_table_plan}

## 9. 数据校验方案
{verification_plan}
```

---

## 八、异常处理
- 源端连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 目标端连接失败时，提示检查网络和租户状态。
- 源端部分视图因权限不足无法查询时，标记该维度异常后继续其余采集。
- 视图不存在时，提示确认版本兼容性（需 OceanBase 4.x MySQL 租户）。
- 本技能仅做只读查询与方案设计，不执行任何 DDL/DML，单次执行耗时 ≤10s，无第三方依赖、无常驻逻辑。

## 九、输出格式
- 结构化输出迁移方案，包含：
  - 源端信息汇总（数据库/表/数据量/对象统计）
  - 兼容性评估结果（按对象类型分级：ok/warning/critical）
  - 不兼容项明细与改造建议
  - 目标端资源配置建议
  - 迁移步骤规划（含时间窗口估算）
  - 切换与回退方案
  - 风险评估与应对措施
  - 迁移前检查清单
- 标注租户模式为 MySQL 租户及评估时间