---
name: "db-oceanbase-migrate-oracle"
description: "OceanBase Oracle 租户迁移执行技能（高危）。核心能力：OMS 迁移任务管理（创建/启动/停止/暂停/恢复/删除）、全量迁移执行、增量同步监控（LogMiner/OGG）、数据校验执行、迁移切换执行、回退执行、PL 对象迁移管理。适用场景：Oracle → OceanBase Oracle 租户数据迁移执行、OMS 迁移链路操作、迁移任务编排与监控、切换与回退操作、PL/SQL 对象迁移管理。功能限制：迁移为高危操作，影响源端与目标端，执行前须通过预检校验与二次确认；不执行迁移方案设计与评估（请使用 db-oceanbase-plan-migration-oracle）、不执行备份恢复操作；迁移为异步任务，命令执行后需通过查询视图/OMS API 确认完成状态。"
version: "v1.0.0"
tags: db-ops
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
    desc: "目标 OceanBase Oracle 租户名"
  - name: "source_host"
    type: "string"
    required: true
    default: ""
    desc: "源端 Oracle 实例地址（host:port/service_name）"
  - name: "source_schema"
    type: "string"
    required: false
    default: ""
    desc: "源端 Oracle Schema 名（可选，不填则迁移所有业务 Schema）"
  - name: "migration_tool"
    type: "string"
    required: false
    default: "oms"
    desc: "迁移工具选择：oms（OMS 迁移服务）/ obloader（OBLoader 命令行）"
  - name: "operation_type"
    type: "string"
    required: true
    default: ""
    desc: "操作类型：precheck（迁移前预检）/ full_migrate（全量迁移）/ incremental_sync（增量同步）/ pl_migrate（PL 对象迁移）/ validate（数据校验）/ cutover（切换）/ rollback（回退）/ status（查询迁移状态）/ pause（暂停迁移）/ resume（恢复迁移）/ stop（停止迁移）"
  - name: "oms_endpoint"
    type: "string"
    required: false
    default: ""
    desc: "OMS 服务地址（可选，使用 OMS 工具时必填；格式：http://host:port）"
  - name: "migration_project_id"
    type: "string"
    required: false
    default: ""
    desc: "OMS 迁移项目 ID（可选，已有迁移项目时指定，用于状态查询/暂停/恢复/停止操作）"
  - name: "table_filter"
    type: "string"
    required: false
    default: ""
    desc: "表过滤规则（可选，格式：schema1.* 或 schema1.table1,schema2.table2，不填则迁移所有表）"
  - name: "parallel_threads"
    type: "string"
    required: false
    default: "4"
    desc: "全量迁移并行通道数（可选，默认 4）"
  - name: "description"
    type: "string"
    required: false
    default: ""
    desc: "迁移操作描述信息（可选，便于识别迁移任务用途）"
support_db: oceanbase-4.x-oracle
safe_level: "modify"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase Oracle 租户迁移执行

本技能为 OceanBase 4.x Oracle 租户提供迁移执行能力，支持 OMS 迁移任务管理、全量迁移、增量同步（LogMiner/OGG）、数据校验、PL 对象迁移、切换与回退操作。迁移为高危操作，执行前须通过预检校验与二次确认。仅适用于 Oracle 租户模式。

---

## 核心能力
- **OMS 迁移任务管理**：创建迁移项目、配置迁移链路（源端 Oracle→目标端 OceanBase Oracle 租户）、启动/停止/暂停/恢复迁移任务、删除迁移项目
- **全量迁移执行**：启动全量数据迁移、迁移进度监控、大表/LOB 并行迁移、限速控制
- **增量同步监控**：启动增量同步（LogMiner/OGG）、增量延迟监控、增量状态查询
- **PL 对象迁移管理**：包/包体/存储过程/函数/触发器/类型/序列/同义词迁移、编译验证、迁移状态跟踪
- **数据校验执行**：行数校验、全量校验、增量校验、序列值校验、校验结果分析
- **迁移切换执行**：源端停写确认、增量归零等待、最终校验、序列值校对、切换数据源
- **回退执行**：反向增量同步、回退切换、源端数据恢复确认
- **OBLoader 命令行迁移**：导出 Oracle 数据、导入至目标端、进度跟踪

## 适用场景
- Oracle（RAC/单实例/Exadata）迁移至 OceanBase Oracle 租户的迁移执行
- OMS 迁移链路操作（创建项目、启动任务、暂停/恢复、切换/回退）
- 迁移任务编排与自动化调度
- 迁移进度监控与状态跟踪
- 迁移异常处理（暂停、恢复、回退）
- PL/SQL 对象迁移与编译验证

## 功能限制 / 安全边界
- 本技能为 modify 安全等级（tags: db-ops），高危操作，执行迁移任务管理命令
- **迁移操作影响源端与目标端**：全量迁移对源端有读取负载，增量同步持续读取源端 Redo/Archive Log
- **切换操作不可逆**：切换后数据流向变更，必须二次确认
- **回退操作有数据丢失风险**：回退前须确认反向同步数据完整性
- 迁移命令为异步执行，命令返回仅表示任务已提交，需通过视图/OMS API 查询确认完成
- 全量迁移前须确认源端 ARCHIVELOG 模式、SUPPLEMENTAL LOG DATA 已开启
- 增量同步前须确认全量迁移已完成
- 切换前须确认增量延迟 < 5s、最终校验通过、序列值已校对
- PL 对象迁移前须确认包/过程/函数/类型兼容性评估已完成
- 不执行迁移方案设计与兼容性评估（请使用 `db-oceanbase-plan-migration-oracle`）
- 不执行备份恢复操作
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x Oracle 租户，MySQL 租户请使用 `db-oceanbase-migrate-mysql`

---

## 一、推理框架：迁移执行链

```
用户提出 OceanBase Oracle 租户迁移执行需求
    |
    v
[1] 迁移前预检（precheck）
    | 源端环境检查（ARCHIVELOG/SUPPLEMENTAL LOG/账号权限/字符集）
    | 目标端环境检查（租户状态/资源规格/网络连通）
    | 迁移工具检查（OMS 可用性/LogMiner 配置/OGG 配置）
    v
[2] 迁移任务创建与配置
    | OMS 创建迁移项目（源端 Oracle→目标端 OceanBase Oracle 租户链路）
    | 配置全量迁移参数（并行通道/限速/大表策略/LOB 通道）
    | 配置增量同步参数（LogMiner/OGG/延迟阈值）
    | 配置 PL 对象迁移策略（包/过程/函数/触发器/类型/序列/同义词）
    | 配置数据校验策略
    v
[3] 结构迁移
    | 启动结构迁移任务
    | 对象迁移（表结构/索引/约束/注释）
    | 序列创建（从当前值 + 安全余量开始）
    | 结构迁移结果验证
    v
[4] 全量数据迁移
    | 启动全量迁移任务
    | 迁移进度监控（行数/数据量/速率/预估剩余时间）
    | 大表迁移进度跟踪（按分区/按主键范围）
    | LOB 大字段迁移进度跟踪
    v
[5] 增量同步
    | 启动增量同步任务（LogMiner/OGG）
    | 增量延迟监控（正常 < 5s）
    | 增量数据校验
    v
[6] PL 对象迁移
    | 启动 PL 对象迁移任务
    | 包/包体迁移（自动迁移 + 手动改写）
    | 存储过程/函数迁移
    | 触发器迁移
    | 类型/类型体迁移（手动处理）
    | 同义词/DBLink 迁移
    | PL 对象编译验证
    v
[7] 数据校验
    | 全量校验（行数/数据比对）
    | 增量校验（持续校验增量数据）
    | 序列值校验
    | 校验结果分析（不一致项明细）
    v
[8] 迁移切换
    | 源端停写确认
    | 增量延迟归零等待
    | 最终数据校验
    | 序列值最终校对
    | 切换数据源 → 目标端 OceanBase
    | 反向增量同步启动（用于回退准备）
    v
[9] 回退（如需要）
    | 目标端停写
    | 反向增量同步回写源端
    | 切换数据源 → 源端 Oracle
    | 源端数据恢复确认
```

---

## 二、迁移前预检

### 2.1 源端 Oracle 环境检查

#### 检查归档日志与补充日志

```sql
-- 检查归档日志模式
SELECT LOG_MODE FROM V$DATABASE;
-- 必须为 ARCHIVELOG

-- 检查补充日志状态
SELECT SUPPLEMENTAL_LOG_DATA_MIN,
       SUPPLEMENTAL_LOG_DATA_PK,
       SUPPLEMENTAL_LOG_DATA_ALL
FROM V$DATABASE;

-- 检查强制日志模式
SELECT FORCE_LOGGING FROM V$DATABASE;
```

#### 检查源端账号权限

```sql
-- 检查当前账号权限
SELECT * FROM USER_SYS_PRIVS;
SELECT * FROM USER_ROLE_PRIVS;
-- 迁移所需权限：SELECT ANY TABLE、SELECT ANY DICTIONARY、FLASHBACK ANY TABLE（可选）
-- 增量同步额外权限：LOG_READER（LogMiner）或 OGG 相关权限
```

#### 检查源端 Schema 与表清单

```sql
SELECT
    OWNER,
    TABLE_NAME,
    TABLESPACE_NAME,
    NUM_ROWS,
    ROUND(SUM(BYTES) / 1024 / 1024 / 1024, 2) AS total_gb,
    PARTITIONED,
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
GROUP BY OWNER, TABLE_NAME, TABLESPACE_NAME, NUM_ROWS, PARTITIONED, LAST_ANALYZED
ORDER BY total_gb DESC;
```

#### 检查无主键表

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
AND NOT EXISTS (
    SELECT 1 FROM DBA_CONSTRAINTS c
    WHERE c.OWNER = t.OWNER
      AND c.TABLE_NAME = t.TABLE_NAME
      AND c.CONSTRAINT_TYPE = 'P'
)
GROUP BY OWNER, TABLE_NAME, NUM_ROWS
ORDER BY total_gb DESC NULLS LAST;
```

#### 检查字符集

```sql
-- 检查数据库字符集
SELECT * FROM NLS_DATABASE_PARAMETERS
WHERE PARAMETER IN ('NLS_CHARACTERSET', 'NLS_NCHAR_CHARACTERSET', 'NLS_LANGUAGE', 'NLS_TERRITORY');
```

#### 检查 LOB 字段

```sql
SELECT
    OWNER,
    TABLE_NAME,
    COLUMN_NAME,
    SEGMENT_NAME,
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

#### 检查序列当前值

```sql
SELECT
    SEQUENCE_OWNER,
    SEQUENCE_NAME,
    MIN_VALUE,
    MAX_VALUE,
    INCREMENT_BY,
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

### 2.2 目标端 OceanBase 环境检查

#### 检查目标租户信息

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

#### 检查目标租户资源

```sql
SELECT
    t.TENANT_NAME,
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

#### 检查目标端是否存在同名对象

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

### 2.3 预检输出模板

```text
=== OceanBase Oracle 租户迁移预检报告 ===

## 1. 源端信息
- 源端地址：{source_host}
- Oracle 版本：{source_version}
- 归档模式：{log_mode}（必须为 ARCHIVELOG）
- SUPPLEMENTAL LOG：{supp_log}（必须为 YES）
- 字符集：{charset}（建议 AL32UTF8）
- 迁移 Schema 数：{schema_count} 个
- 迁移表数量：{table_count} 张
- 总数据量：{total_size_gb} GB
- 无主键表数：{no_pk_count}（必须为 0，否则需先处理）
- LOB 表数：{lob_table_count} 张
- 序列数：{seq_count} 个

## 2. 目标端信息
- 目标端地址：{target_host}
- OceanBase 版本：{target_version}
- 目标租户：{tenant_name}
- 租户状态：{status}（必须为 NORMAL）
- CPU：{cpu} 核
- 内存：{mem} GB
- 可用磁盘：{disk} GB

## 3. 预检结果
| 检查项 | 状态 | 说明 |
|--------|------|------|
| 源端 ARCHIVELOG 模式 | {result} | {detail} |
| 源端 SUPPLEMENTAL LOG | {result} | {detail} |
| 源端账号权限 | {result} | {detail} |
| 源端字符集 | {result} | {detail} |
| 无主键表检查 | {result} | {detail} |
| 目标端租户状态 | {result} | {detail} |
| 目标端磁盘空间 | {result} | {detail} |
| 网络连通性 | {result} | {detail} |
| 迁移工具可用性 | {result} | {detail} |

## 4. 结论
- 预检状态：{pass/fail}
- 阻塞项：{blocking_items}
- 告警项：{warning_items}
```

---

## 三、OMS 迁移任务管理

### 3.1 OMS 迁移项目创建

```text
OMS 迁移项目创建流程：
1. 登录 OMS 控制台或调用 OMS API
2. 创建迁移项目，指定项目名称与描述
3. 配置源端数据源（Oracle 连接信息：host/port/service_name）
4. 配置目标端数据源（OceanBase Oracle 租户连接信息）
5. 选择迁移对象（指定 Schema/表范围）
6. 配置迁移选项：
   - 全量迁移：并行通道数、限速、大表拆分策略、LOB 通道
   - 增量同步：LogMiner/OGG 方式、增量延迟阈值
   - 结构迁移：表结构/索引/约束/注释
   - PL 对象迁移：包/包体/存储过程/函数/触发器/类型/序列/同义词
   - 数据校验：全量校验/增量校验/抽样校验
7. 预检查（OMS 自动校验源端/目标端连通性、权限、对象兼容性）
8. 创建迁移项目
```

### 3.2 OMS 迁移任务操作

| 操作 | 说明 | 前置条件 | 注意事项 |
|------|------|---------|---------|
| 启动全量迁移 | 启动全量数据迁移任务 | 迁移项目创建成功、预检查通过 | 全量迁移对源端有读取负载 |
| 启动增量同步 | 启动增量数据同步任务（LogMiner/OGG） | 全量迁移已完成 | 增量同步持续读取 Redo/Archive Log |
| 启动 PL 迁移 | 启动 PL 对象迁移任务 | 全量迁移已完成 | 编译失败需手动改写 |
| 暂停迁移 | 暂停全量迁移或增量同步 | 任务运行中 | 暂停后恢复可能影响数据一致性 |
| 恢复迁移 | 恢复暂停的迁移任务 | 任务处于暂停状态 | 恢复后增量同步从断点继续 |
| 停止迁移 | 停止迁移任务 | 任务运行中 | 停止后无法恢复，需重新开始 |
| 启动切换 | 执行迁移切换操作 | 增量延迟 < 5s、校验通过、序列值已校对 | 切换前须确认源端已停写 |
| 启动回退 | 执行回退操作 | 反向增量同步已完成 | 回退前须确认反向同步数据完整 |

### 3.3 OMS 迁移状态查询

```text
OMS 迁移状态查询：
1. 登录 OMS 控制台或调用 OMS API
2. 查询迁移项目状态：
   - 全量迁移状态：RUNNING / COMPLETED / FAILED / PAUSED
   - 增量同步状态：RUNNING / COMPLETED / FAILED / PAUSED
   - PL 对象迁移状态：RUNNING / COMPLETED / FAILED / PAUSED
   - 增量延迟：{delay_seconds} 秒
   - 全量迁移进度：{progress}%
   - 全量迁移速率：{rate} MB/s
3. 查询迁移任务详情：
   - 全量迁移：已迁移行数、已迁移数据量、预估剩余时间
   - 增量同步：已同步事务数、当前延迟、延迟趋势
   - PL 对象迁移：已迁移对象数、编译成功数、编译失败数
   - 数据校验：校验进度、校验结果、不一致项明细
```

---

## 四、全量数据迁移

### 4.1 全量迁移执行流程

```text
全量迁移执行步骤：
1. 确认预检通过，源端无无主键表
2. 确认目标端无同名 Schema/对象冲突
3. 启动 OMS 全量迁移任务（或执行 OBLoader 命令）
4. 监控迁移进度（行数、数据量、速率）
5. 大表迁移进度跟踪（按表/分区粒度监控）
6. LOB 大字段迁移进度跟踪
7. 全量迁移完成后，启动全量数据校验
8. 全量校验通过后，启动增量同步
```

### 4.2 OBLoader 全量迁移

#### 导出源端 Oracle 数据

```bash
# 导出指定 Schema 的表结构
obloader --host ${source_host} --port ${source_port} \
    --user ${source_user} --password ${source_password} \
    --service-name ${service_name} \
    --schema ${source_schema} \
    --export --ddl --output-dir /data/export/schema

# 导出指定 Schema 的数据（CSV 格式）
obloader --host ${source_host} --port ${source_port} \
    --user ${source_user} --password ${source_password} \
    --service-name ${service_name} \
    --schema ${source_schema} \
    --export --csv --output-dir /data/export/data \
    --threads ${parallel_threads}
```

#### 导入至目标端

```bash
# 导入表结构到 OceanBase Oracle 租户
obloader --host ${target_host} --port ${target_port} \
    --user ${target_user} --password ${target_password} \
    --tenant ${tenant_name} --schema ${target_schema} \
    --import --ddl --input-dir /data/export/schema

# 导入数据到 OceanBase Oracle 租户
obloader --host ${target_host} --port ${target_port} \
    --user ${target_user} --password ${target_password} \
    --tenant ${tenant_name} --schema ${target_schema} \
    --import --csv --input-dir /data/export/data \
    --threads ${parallel_threads}
```

### 4.3 全量迁移进度监控

```sql
-- 查询目标端已有数据量（对比源端）
SELECT
    OWNER,
    OBJECT_TYPE,
    COUNT(*) AS object_count
FROM SYS.DBA_OBJECTS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
  AND OBJECT_TYPE = 'TABLE'
GROUP BY OWNER, OBJECT_TYPE
ORDER BY OWNER;

-- 查询目标端数据量（按 Schema 统计）
SELECT
    OWNER,
    COUNT(*) AS table_count,
    SUM(NUM_ROWS) AS total_rows
FROM SYS.DBA_TABLES
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
GROUP BY OWNER
ORDER BY total_rows DESC;
```

---

## 五、增量同步

### 5.1 增量同步启动

```text
增量同步启动步骤：
1. 确认全量迁移已完成
2. 确认全量数据校验通过
3. 确认源端 LogMiner 或 OGG 配置正确
4. 启动 OMS 增量同步任务
5. 监控增量延迟（目标：< 5s）
6. 持续增量校验
```

### 5.2 增量同步监控

```text
增量同步监控指标：
- 增量方式：LogMiner / OGG
- 增量延迟：当前延迟时间（秒），正常 < 5s
- 增量事务数：已同步的 Redo/Archive Log 事务数量
- 增量速率：每秒同步事务数（TPS）
- 延迟趋势：延迟是否在增长或下降
- 异常告警：延迟超过阈值时的告警信息
- LogMiner 状态：LogMiner 进程是否正常
- Archive Log 切换频率：Archive Log 切换是否过于频繁
```

### 5.3 增量延迟处理

| 延迟状况 | 处理措施 |
|----------|---------|
| 延迟 < 5s | 正常，继续监控 |
| 延迟 5s-30s | 关注，检查源端写入量与目标端写入性能 |
| 延迟 30s-5min | 告警，检查源端 Redo 产生速率、网络带宽、目标端性能 |
| 延迟 > 5min | 紧急，暂停增量同步、排查原因（LogMiner 异常/大事务/网络故障）、考虑扩容 |

---

## 六、PL 对象迁移

### 6.1 PL 对象迁移执行流程

```text
PL 对象迁移执行步骤：
1. 确认全量迁移已完成
2. 启动 OMS PL 对象迁移任务
3. 迁移顺序：
   (1) 序列（SEQUENCE）—— 从当前值 + 安全余量开始
   (2) 类型（TYPE）—— 注意嵌套表/VARRAY 需手动处理
   (3) 包规范（PACKAGE）
   (4) 包体（PACKAGE BODY）
   (5) 存储过程（PROCEDURE）
   (6) 函数（FUNCTION）
   (7) 触发器（TRIGGER）
   (8) 同义词（SYNONYM）
   (9) DBLink —— 手动迁移
   (10) 物化视图（MATERIALIZED VIEW）—— 手动迁移
4. 编译验证：检查每个 PL 对象编译状态
5. 编译失败处理：分析失败原因，手动改写后重新编译
6. 功能测试：冒烟测试验证关键 PL 对象功能
```

### 6.2 PL 对象编译验证

```sql
-- 检查 PL 对象编译状态
SELECT
    OWNER,
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS,
    CREATED,
    LAST_DDL_TIME
FROM SYS.DBA_OBJECTS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
  AND OBJECT_TYPE IN ('PROCEDURE', 'FUNCTION', 'PACKAGE', 'PACKAGE BODY', 'TYPE', 'TYPE BODY', 'TRIGGER')
ORDER BY OWNER, OBJECT_TYPE, OBJECT_NAME;

-- 检查编译失败的 PL 对象
SELECT
    OWNER,
    NAME,
    TYPE,
    LINE,
    POSITION,
    TEXT
FROM SYS.DBA_ERRORS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
ORDER BY OWNER, NAME, SEQUENCE;
```

### 6.3 PL 对象迁移策略

| 对象类型 | 迁移方式 | 注意事项 |
|----------|---------|---------|
| 序列 | OMS 自动迁移 | 迁移后需校对当前值，设置 CACHE + 安全余量 |
| 包/包体 | OMS 自动迁移 | 编译失败需手动改写，注意 Oracle 特有内置包依赖 |
| 存储过程 | OMS 自动迁移 | 注意自治事务、动态 SQL 限制 |
| 函数 | OMS 自动迁移 | 注意管道函数、分析函数限制 |
| 触发器 | OMS 自动迁移 | 注意复合触发器、INSTEAD OF 触发器限制 |
| 类型/类型体 | 手动迁移 | 嵌套表/VARRAY 需改造为关联表 |
| 同义词 | OMS 自动迁移 | 私有同义词基本兼容，公共同义词需注意权限 |
| DBLink | 手动迁移 | 需验证目标端 DBLink 支持 |
| 物化视图 | 手动迁移 | 刷新方式可能不同 |

---

## 七、数据校验

### 7.1 校验执行流程

```text
数据校验执行步骤：
1. 全量迁移完成后：启动全量行数校验
2. 全量行数校验通过后：启动全量数据校验
3. 增量同步期间：持续增量校验
4. 序列值校验：确认序列当前值是否正确
5. 切换前：执行最终全量校验
6. 校验结果分析：不一致项明细与处理
```

### 7.2 目标端数据量校验

```sql
-- 按 Schema 统计目标端数据量
SELECT
    OWNER,
    COUNT(*) AS table_count,
    SUM(NUM_ROWS) AS total_rows
FROM SYS.DBA_TABLES
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
GROUP BY OWNER
ORDER BY total_rows DESC;

-- 按表统计目标端行数（需将源端结果导出后对比）
SELECT
    OWNER,
    TABLE_NAME,
    NUM_ROWS,
    LAST_ANALYZED
FROM SYS.DBA_TABLES
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
ORDER BY OWNER, TABLE_NAME;
```

### 7.3 序列值校验

```sql
-- 查询目标端序列当前值
SELECT
    SEQUENCE_OWNER,
    SEQUENCE_NAME,
    MIN_VALUE,
    MAX_VALUE,
    INCREMENT_BY,
    CACHE_SIZE,
    LAST_NUMBER
FROM SYS.DBA_SEQUENCES
WHERE SEQUENCE_OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
ORDER BY SEQUENCE_OWNER, SEQUENCE_NAME;
```

### 7.4 校验结果模板

```text
=== OceanBase Oracle 租户数据校验报告 ===

## 1. 校验概览
- 校验时间：{check_time}
- 校验类型：{check_type}（全量行数校验 / 全量数据校验 / 增量校验）
- 校验表数：{table_count} 张
- 通过表数：{pass_count} 张
- 不一致表数：{diff_count} 张

## 2. 不一致明细
| Schema | 表名 | 源端行数 | 目标端行数 | 差异 | 处理建议 |
|--------|------|---------|-----------|------|---------|
| {schema} | {table} | {src_rows} | {tgt_rows} | {diff} | {suggestion} |

## 3. 序列值校验
| Schema | 序列名 | 源端当前值 | 目标端当前值 | 差异 | 处理建议 |
|--------|--------|-----------|-------------|------|---------|
| {schema} | {seq} | {src_val} | {tgt_val} | {diff} | {suggestion} |

## 4. PL 对象校验
| Schema | 对象类型 | 总数 | 编译成功 | 编译失败 | 处理建议 |
|--------|---------|------|---------|---------|---------|
| {schema} | {type} | {total} | {pass} | {fail} | {suggestion} |

## 5. 校验结论
- 校验状态：{pass/fail}
- 处理建议：{suggestion}
```

---

## 八、迁移切换

### 8.1 切换执行流程

```text
迁移切换执行步骤：
1. 确认增量延迟 < 5s
2. 确认最终数据校验通过
3. 确认 PL 对象编译全部通过（或失败项已确认可接受）
4. 确认序列值已校对
5. 确认源端已停写（业务停服或设置为只读）
6. 等待增量延迟归零（所有 Redo/Archive Log 已同步至目标端）
7. 执行最终数据校验
8. 执行最终序列值校对
9. 执行 OMS 切换操作
10. 切换数据源连接 → 目标端 OceanBase
11. 启动反向增量同步（OMS 反向同步，用于回退准备）
12. 业务验证（冒烟测试 + 核心业务回归）
13. 切换完成确认
```

### 8.2 切换前必检清单

```text
切换前必检清单：
[ ] 源端已停写（业务停服或 ALTER SYSTEM QUIESCE RESTRICTED）
[ ] 增量延迟已归零（延迟 < 1s）
[ ] 最终全量校验通过（所有表行数一致）
[ ] 关键业务表数据抽样校验通过
[ ] 序列值校对通过（所有序列值正确）
[ ] PL 对象编译全部通过（或失败项已确认可接受）
[ ] 反向增量同步链路已配置
[ ] 回退方案已确认
[ ] 业务验证脚本已准备
[ ] 切换窗口已确认
[ ] 相关人员已通知到位
```

### 8.3 切换后验证

```sql
-- 验证目标端租户状态
SELECT
    TENANT_NAME,
    TENANT_TYPE,
    COMPATIBILITY_MODE,
    STATUS
FROM SYS.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}';

-- 验证目标端数据量
SELECT
    OWNER,
    COUNT(*) AS table_count,
    SUM(NUM_ROWS) AS total_rows
FROM SYS.DBA_TABLES
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
GROUP BY OWNER
ORDER BY total_rows DESC;

-- 验证目标端无异常会话
SELECT
    SID,
    SERIAL#,
    USERNAME,
    STATUS,
    MACHINE,
    PROGRAM,
    SQL_ID,
    LAST_CALL_ET
FROM SYS.V$SESSION
WHERE USERNAME IS NOT NULL
  AND USERNAME NOT IN ('SYS', 'SYSTEM', 'OCEANBASE')
  AND STATUS = 'ACTIVE'
ORDER BY LAST_CALL_ET DESC;
```

---

## 九、回退执行

### 9.1 回退执行流程

```text
回退执行步骤：
1. 确认需要回退（业务验证失败或数据异常）
2. 目标端停写（确认无新数据写入）
3. 确认反向增量同步已完成（目标端数据已同步回源端）
4. 执行源端数据恢复确认：
   - 源端数据行数校验
   - 关键业务表数据抽样校验
   - 序列值校对
5. 切换数据源连接 → 源端 Oracle
6. 业务验证（冒烟测试 + 核心业务回归）
7. 回退完成确认
8. 清理目标端迁移对象（可选）
```

### 9.2 回退前必检清单

```text
回退前必检清单：
[ ] 目标端已停写
[ ] 反向增量同步延迟已归零（延迟 < 1s）
[ ] 反向同步数据校验通过
[ ] 源端数据完整性确认
[ ] 源端序列值确认
[ ] 回退窗口已确认
[ ] 相关人员已通知到位
```

### 9.3 回退后验证

```sql
-- 验证源端 Oracle 数据完整性
SELECT
    OWNER,
    COUNT(*) AS table_count,
    SUM(NUM_ROWS) AS total_rows
FROM DBA_TABLES
WHERE OWNER NOT IN (
    'SYS', 'SYSTEM', 'DBSNMP', 'SYSMAN', 'OUTLN', 'APPQOSSYS',
    'ORACLE_OCM', 'XDB', 'ANONYMOUS', 'CTXSYS', 'DIP', 'MDDATA',
    'MDSYS', 'ORDDATA', 'ORDPLUGINS', 'ORDSYS', 'SI_INFORMTN_SCHEMA',
    'WMSYS', 'OJVMSYS', 'LBACSYS', 'AUDSYS'
)
GROUP BY OWNER
ORDER BY total_rows DESC;
```

---

## 十、大表与 LOB 迁移策略

| 策略 | 说明 | 适用场景 | 操作方式 |
|------|------|---------|---------|
| 按分区迁移 | 按 Oracle 分区逐个迁移 | 分区表 | OMS 分区级迁移 |
| 按主键范围分批 | 按主键 ID 范围分段迁移 | 无分区但有大表 | OMS 大表拆分 + 并行通道 |
| 按日期范围分批 | 按时间列分段迁移 | 有时间列的大表 | OMS 大表拆分 |
| 并行通道 | 多表并行 / 单表多分片并行 | 多表或大表 | OMS 并行通道数配置 |
| LOB 专有通道 | LOB 数据单独迁移通道 | 包含大量 LOB 的表 | OMS LOB 通道配置 |
| 限速 | 控制迁移速率避免影响源端 | 源端负载高 | OMS 限速配置 |
| 无主键表处理 | 添加 ROWID 隐藏列 / 按 ROWID 分批 | 历史遗留无主键表 | 迁移前添加主键，或使用 OBLoader 行级迁移 |

---

## 十一、迁移状态输出模板

```text
=== OceanBase Oracle 租户迁移执行报告 ===

## 1. 迁移概述
- 源端：{source_type} {source_host} Oracle {source_version}
- 目标端：OceanBase {target_version} Oracle 租户 {target_tenant}
- 迁移工具：{migration_tool}
- 迁移项目 ID：{project_id}
- 操作类型：{operation_type}
- 执行时间：{execution_time}

## 2. 迁移进度
- 当前阶段：{current_phase}（全量迁移 / 增量同步 / PL 对象迁移 / 校验 / 切换 / 回退）
- 进度：{progress}%
- 全量迁移：{full_rows} 行 / {full_size} GB，速率 {rate} MB/s
- 增量同步：延迟 {delay} 秒，已同步 {sync_txns} 事务，方式 {sync_method}
- PL 对象迁移：已迁移 {pl_total} 个，编译成功 {pl_pass} 个，编译失败 {pl_fail} 个
- 数据校验：校验 {checked_tables} 张表，通过 {pass_tables} 张

## 3. 迁移状态
- 全量迁移状态：{full_status}
- 增量同步状态：{incremental_status}
- PL 对象迁移状态：{pl_status}
- 数据校验状态：{validate_status}
- 切换状态：{cutover_status}

## 4. PL 对象编译失败明细
| Schema | 对象名 | 对象类型 | 错误信息 | 处理建议 |
|--------|--------|---------|---------|---------|
| {schema} | {name} | {type} | {error} | {suggestion} |

## 5. 异常/告警
{anomalies}

## 6. 后续操作建议
{suggestions}
```

---

## 十二、异常处理
- 源端连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 目标端连接失败时，提示检查网络和租户状态。
- 源端 ARCHIVELOG 未开启时，提示必须开启归档日志模式。
- 源端 SUPPLEMENTAL LOG 未开启时，提示开启补充日志命令。
- 无主键表存在时，提示表名与建议处理方式，阻止迁移继续。
- 目标端存在同名 Schema/对象冲突时，提示冲突对象清单，要求用户确认处理方式。
- 全量迁移失败时，提示检查 OMS 任务日志、源端/目标端资源、网络状况。
- 增量同步延迟过大时，提示检查源端 Redo 产生速率、LogMiner 状态、目标端写入性能、网络带宽。
- PL 对象编译失败时，输出编译失败明细与错误信息，建议手动改写。
- 数据校验不一致时，输出不一致明细表，提示处理建议。
- 序列值不一致时，输出序列值差异明细，提示修正命令。
- 切换操作须二次确认，确认后执行。
- 回退操作须二次确认，确认后执行。
- 本技能仅做迁移任务管理与状态查询，不执行 DDL/DML 数据操作，单次执行耗时 ≤10s，无第三方依赖、无常驻逻辑。

## 十三、输出格式
- 结构化输出迁移执行报告，包含：
  - 迁移概述（源端/目标端/工具/项目ID）
  - 预检结果（通过/阻塞/告警项）
  - 迁移进度（当前阶段/进度百分比/速率/延迟）
  - 迁移状态（各阶段状态）
  - PL 对象迁移状态（编译成功/失败明细）
  - 数据校验结果（通过/不一致明细）
  - 序列值校验结果
  - 异常/告警信息
  - 后续操作建议
- 标注租户模式为 Oracle 租户及执行时间