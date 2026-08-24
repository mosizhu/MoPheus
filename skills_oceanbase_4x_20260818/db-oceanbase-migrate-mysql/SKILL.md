---
name: "db-oceanbase-migrate-mysql"
description: "OceanBase MySQL 租户迁移执行技能（高危）。核心能力：OMS 迁移任务管理（创建/启动/停止/暂停/恢复/删除）、全量迁移执行、增量同步监控、数据校验执行、迁移切换执行、回退执行。适用场景：MySQL → OceanBase MySQL 租户数据迁移执行、OMS 迁移链路操作、迁移任务编排与监控、切换与回退操作。功能限制：迁移为高危操作，影响源端与目标端，执行前须通过预检校验与二次确认；不执行迁移方案设计与评估（请使用 db-oceanbase-plan-migration-mysql）、不执行备份恢复操作；迁移为异步任务，命令执行后需通过查询视图/OMS API 确认完成状态。"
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
    desc: "目标 OceanBase MySQL 租户名"
  - name: "source_host"
    type: "string"
    required: true
    default: ""
    desc: "源端 MySQL 实例地址（host:port）"
  - name: "source_db_name"
    type: "string"
    required: false
    default: ""
    desc: "源端待迁移数据库名（可选，不填则迁移所有业务库）"
  - name: "migration_tool"
    type: "string"
    required: false
    default: "oms"
    desc: "迁移工具选择：oms（OMS 迁移服务）/ obloader（OBLoader 命令行）"
  - name: "operation_type"
    type: "string"
    required: true
    default: ""
    desc: "操作类型：precheck（迁移前预检）/ full_migrate（全量迁移）/ incremental_sync（增量同步）/ validate（数据校验）/ cutover（切换）/ rollback（回退）/ status（查询迁移状态）/ pause（暂停迁移）/ resume（恢复迁移）/ stop（停止迁移）"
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
    desc: "表过滤规则（可选，格式：db1.* 或 db1.table1,db2.table2，不填则迁移所有表）"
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
support_db: oceanbase-4.x-mysql
safe_level: "modify"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase MySQL 租户迁移执行

本技能为 OceanBase 4.x MySQL 租户提供迁移执行能力，支持 OMS 迁移任务管理、全量迁移、增量同步、数据校验、切换与回退操作。迁移为高危操作，执行前须通过预检校验与二次确认。仅适用于 MySQL 租户模式。

---

## 核心能力
- **OMS 迁移任务管理**：创建迁移项目、配置迁移链路（源端→目标端）、启动/停止/暂停/恢复迁移任务、删除迁移项目
- **全量迁移执行**：启动全量数据迁移、迁移进度监控、大表并行迁移、限速控制
- **增量同步监控**：启动增量同步、增量延迟监控、增量状态查询
- **数据校验执行**：行数校验、全量校验、增量校验、校验结果分析
- **迁移切换执行**：源端停写确认、增量归零等待、最终校验、切换数据源
- **回退执行**：反向增量同步、回退切换、源端数据恢复确认
- **OBLoader 命令行迁移**：导出 CSV/SQL 文件、导入至目标端、进度跟踪

## 适用场景
- MySQL（RDS/自建/云上）迁移至 OceanBase MySQL 租户的迁移执行
- OMS 迁移链路操作（创建项目、启动任务、暂停/恢复、切换/回退）
- 迁移任务编排与自动化调度
- 迁移进度监控与状态跟踪
- 迁移异常处理（暂停、恢复、回退）

## 功能限制 / 安全边界
- 本技能为 modify 安全等级（tags: db-ops），高危操作，执行迁移任务管理命令
- **迁移操作影响源端与目标端**：全量迁移对源端有读取负载，增量同步持续读取源端 binlog
- **切换操作不可逆**：切换后数据流向变更，必须二次确认
- **回退操作有数据丢失风险**：回退前须确认反向同步数据完整性
- 迁移命令为异步执行，命令返回仅表示任务已提交，需通过视图/OMS API 查询确认完成
- 全量迁移前须确认源端 binlog_format=ROW、binlog_row_image=FULL
- 增量同步前须确认全量迁移已完成
- 切换前须确认增量延迟 < 5s 且最终校验通过
- 不执行迁移方案设计与兼容性评估（请使用 `db-oceanbase-plan-migration-mysql`）
- 不执行备份恢复操作
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x MySQL 租户，Oracle 租户请使用 `db-oceanbase-migrate-oracle`

---

## 一、推理框架：迁移执行链

```
用户提出 OceanBase MySQL 租户迁移执行需求
    |
    v
[1] 迁移前预检（precheck）
    | 源端环境检查（binlog 配置、server_id、账号权限）
    | 目标端环境检查（租户状态、资源规格、网络连通）
    | 迁移工具检查（OMS 可用性、OBLoader 环境）
    v
[2] 迁移任务创建与配置
    | OMS 创建迁移项目（源端→目标端链路）
    | 配置全量迁移参数（并行通道、限速、大表策略）
    | 配置增量同步参数（binlog 解析、延迟阈值）
    | 配置数据校验策略
    v
[3] 结构迁移
    | 启动结构迁移任务
    | 对象迁移（表结构、索引、视图、存储过程/函数/触发器）
    | 结构迁移结果验证
    v
[4] 全量数据迁移
    | 启动全量迁移任务
    | 迁移进度监控（行数、数据量、速率、预估剩余时间）
    | 大表迁移进度跟踪
    v
[5] 增量同步
    | 启动增量同步任务
    | 增量延迟监控（正常 < 5s）
    | 增量数据校验
    v
[6] 数据校验
    | 全量校验（行数/数据比对）
    | 增量校验（持续校验增量数据）
    | 校验结果分析（不一致项明细）
    v
[7] 迁移切换
    | 源端停写确认
    | 增量延迟归零等待
    | 最终数据校验
    | 切换数据源 → 目标端 OceanBase
    | 反向增量同步启动（用于回退准备）
    v
[8] 回退（如需要）
    | 目标端停写
    | 反向增量同步回写源端
    | 切换数据源 → 源端 MySQL
    | 源端数据恢复确认
```

---

## 二、迁移前预检

### 2.1 源端 MySQL 环境检查

#### 检查 binlog 配置

```sql
-- 检查 binlog 格式与行镜像
SHOW VARIABLES LIKE 'binlog_format';
SHOW VARIABLES LIKE 'binlog_row_image';
SHOW VARIABLES LIKE 'log_bin';
SHOW VARIABLES LIKE 'server_id';

-- 检查 binlog 保留时长
SHOW VARIABLES LIKE 'binlog_expire_logs_seconds';
-- 或 MySQL 5.7 版本
SHOW VARIABLES LIKE 'expire_logs_days';
```

#### 检查源端账号权限

```sql
-- 检查当前账号权限
SHOW GRANTS FOR CURRENT_USER();
-- 迁移所需权限：SELECT（所有业务库）、REPLICATION CLIENT、REPLICATION SLAVE
```

#### 检查源端数据库与表清单

```sql
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    TABLE_TYPE,
    ENGINE,
    TABLE_ROWS,
    ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024, 2) AS total_mb
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
  AND TABLE_TYPE = 'BASE TABLE'
ORDER BY (DATA_LENGTH + INDEX_LENGTH) DESC;
```

#### 检查无主键表（迁移前必须处理）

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

### 2.2 目标端 OceanBase 环境检查

#### 检查目标租户信息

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

#### 检查目标租户资源

```sql
SELECT
    t.TENANT_NAME,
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

#### 检查目标端是否存在同名对象（避免冲突）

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

### 2.3 预检输出模板

```text
=== OceanBase MySQL 租户迁移预检报告 ===

## 1. 源端信息
- 源端地址：{source_host}
- MySQL 版本：{source_version}
- binlog_format：{binlog_format}（必须为 ROW）
- binlog_row_image：{binlog_row_image}（必须为 FULL）
- log_bin：{log_bin}（必须为 ON）
- 迁移数据库数：{db_count} 个
- 迁移表数量：{table_count} 张
- 总数据量：{total_size_gb} GB
- 无主键表数：{no_pk_count}（必须为 0，否则需先处理）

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
| 源端 binlog_format=ROW | {result} | {detail} |
| 源端 binlog_row_image=FULL | {result} | {detail} |
| 源端 log_bin=ON | {result} | {detail} |
| 源端账号权限 | {result} | {detail} |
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
3. 配置源端数据源（MySQL 连接信息）
4. 配置目标端数据源（OceanBase MySQL 租户连接信息）
5. 选择迁移对象（指定数据库/表范围）
6. 配置迁移选项：
   - 全量迁移：并行通道数、限速、大表拆分策略
   - 增量同步：binlog 位点、增量延迟阈值
   - 数据校验：全量校验/增量校验/抽样校验
   - 结构迁移：表结构/索引/视图/存储过程/函数/触发器
7. 预检查（OMS 自动校验源端/目标端连通性、权限、对象兼容性）
8. 创建迁移项目
```

### 3.2 OMS 迁移任务操作

| 操作 | 说明 | 前置条件 | 注意事项 |
|------|------|---------|---------|
| 启动全量迁移 | 启动全量数据迁移任务 | 迁移项目创建成功、预检查通过 | 全量迁移对源端有读取负载 |
| 启动增量同步 | 启动增量数据同步任务 | 全量迁移已完成 | 增量同步持续读取 binlog |
| 暂停迁移 | 暂停全量迁移或增量同步 | 任务运行中 | 暂停后恢复可能影响数据一致性 |
| 恢复迁移 | 恢复暂停的迁移任务 | 任务处于暂停状态 | 恢复后增量同步从断点继续 |
| 停止迁移 | 停止迁移任务 | 任务运行中 | 停止后无法恢复，需重新开始 |
| 启动切换 | 执行迁移切换操作 | 增量延迟 < 5s、校验通过 | 切换前须确认源端已停写 |
| 启动回退 | 执行回退操作 | 反向增量同步已完成 | 回退前须确认反向同步数据完整 |

### 3.3 OMS 迁移状态查询

```text
OMS 迁移状态查询：
1. 登录 OMS 控制台或调用 OMS API
2. 查询迁移项目状态：
   - 全量迁移状态：RUNNING / COMPLETED / FAILED / PAUSED
   - 增量同步状态：RUNNING / COMPLETED / FAILED / PAUSED
   - 增量延迟：{delay_seconds} 秒
   - 全量迁移进度：{progress}%
   - 全量迁移速率：{rate} MB/s
3. 查询迁移任务详情：
   - 全量迁移：已迁移行数、已迁移数据量、预估剩余时间
   - 增量同步：已同步事务数、当前延迟、延迟趋势
   - 数据校验：校验进度、校验结果、不一致项明细
```

---

## 四、全量数据迁移

### 4.1 全量迁移执行流程

```text
全量迁移执行步骤：
1. 确认预检通过，源端无无主键表
2. 确认目标端无同名对象冲突
3. 启动 OMS 全量迁移任务（或执行 OBLoader 命令）
4. 监控迁移进度（行数、数据量、速率）
5. 大表迁移进度跟踪（按表粒度监控）
6. 全量迁移完成后，启动全量数据校验
7. 全量校验通过后，启动增量同步
```

### 4.2 OBLoader 全量迁移

#### 导出源端数据

```bash
# 导出指定数据库的表结构
obloader --host ${source_host} --port ${source_port} \
    --user ${source_user} --password ${source_password} \
    --database ${source_db_name} \
    --export --ddl --output-dir /data/export/schema

# 导出指定数据库的数据（CSV 格式）
obloader --host ${source_host} --port ${source_port} \
    --user ${source_user} --password ${source_password} \
    --database ${source_db_name} \
    --export --csv --output-dir /data/export/data \
    --threads ${parallel_threads}
```

#### 导入至目标端

```bash
# 导入表结构到 OceanBase
obloader --host ${target_host} --port ${target_port} \
    --user ${target_user} --password ${target_password} \
    --tenant ${tenant_name} --database ${target_db_name} \
    --import --ddl --input-dir /data/export/schema

# 导入数据到 OceanBase
obloader --host ${target_host} --port ${target_port} \
    --user ${target_user} --password ${target_password} \
    --tenant ${tenant_name} --database ${target_db_name} \
    --import --csv --input-dir /data/export/data \
    --threads ${parallel_threads}
```

### 4.3 全量迁移进度监控

```sql
-- 查询目标端已有数据量（对比源端）
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    TABLE_ROWS,
    ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024, 2) AS total_mb
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('oceanbase', 'mysql', 'information_schema')
  AND TABLE_TYPE = 'BASE TABLE'
ORDER BY total_mb DESC;
```

---

## 五、增量同步

### 5.1 增量同步启动

```text
增量同步启动步骤：
1. 确认全量迁移已完成
2. 确认全量数据校验通过
3. 启动 OMS 增量同步任务
4. 监控增量延迟（目标：< 5s）
5. 持续增量校验
```

### 5.2 增量同步监控

```text
增量同步监控指标：
- 增量延迟：当前延迟时间（秒），正常 < 5s
- 增量事务数：已同步的 binlog 事务数量
- 增量速率：每秒同步事务数（TPS）
- 延迟趋势：延迟是否在增长或下降
- 异常告警：延迟超过阈值时的告警信息
```

### 5.3 增量延迟处理

| 延迟状况 | 处理措施 |
|----------|---------|
| 延迟 < 5s | 正常，继续监控 |
| 延迟 5s-30s | 关注，检查源端写入量与目标端写入性能 |
| 延迟 30s-5min | 告警，检查源端 binlog 产生速率、网络带宽、目标端性能 |
| 延迟 > 5min | 紧急，暂停增量同步、排查原因、考虑扩容 |

---

## 六、数据校验

### 6.1 校验执行流程

```text
数据校验执行步骤：
1. 全量迁移完成后：启动全量行数校验
2. 全量行数校验通过后：启动全量数据校验
3. 增量同步期间：持续增量校验
4. 切换前：执行最终全量校验
5. 校验结果分析：不一致项明细与处理
```

### 6.2 目标端数据量校验

```sql
-- 按库统计目标端数据量
SELECT
    TABLE_SCHEMA,
    COUNT(*) AS table_count,
    SUM(TABLE_ROWS) AS total_rows,
    SUM(ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024, 2)) AS total_mb
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('oceanbase', 'mysql', 'information_schema')
  AND TABLE_TYPE = 'BASE TABLE'
GROUP BY TABLE_SCHEMA
ORDER BY total_mb DESC;

-- 按表对比源端与目标端行数（需将源端结果导出后对比）
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    TABLE_ROWS,
    ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024, 2) AS total_mb
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('oceanbase', 'mysql', 'information_schema')
  AND TABLE_TYPE = 'BASE TABLE'
ORDER BY TABLE_SCHEMA, TABLE_NAME;
```

### 6.3 校验结果模板

```text
=== OceanBase MySQL 租户数据校验报告 ===

## 1. 校验概览
- 校验时间：{check_time}
- 校验类型：{check_type}（全量行数校验 / 全量数据校验 / 增量校验）
- 校验表数：{table_count} 张
- 通过表数：{pass_count} 张
- 不一致表数：{diff_count} 张

## 2. 不一致明细
| 数据库 | 表名 | 源端行数 | 目标端行数 | 差异 | 处理建议 |
|--------|------|---------|-----------|------|---------|
| {db} | {table} | {src_rows} | {tgt_rows} | {diff} | {suggestion} |

## 3. 校验结论
- 校验状态：{pass/fail}
- 处理建议：{suggestion}
```

---

## 七、迁移切换

### 7.1 切换执行流程

```text
迁移切换执行步骤：
1. 确认增量延迟 < 5s
2. 确认最终数据校验通过
3. 确认源端已停写（业务停服或设置为只读）
4. 等待增量延迟归零（所有 binlog 已同步至目标端）
5. 执行最终数据校验
6. 执行 OMS 切换操作
7. 切换数据源连接 → 目标端 OceanBase
8. 启动反向增量同步（OMS 反向同步，用于回退准备）
9. 业务验证（冒烟测试 + 核心业务回归）
10. 切换完成确认
```

### 7.2 切换前必检清单

```text
切换前必检清单：
[ ] 源端已停写（业务停服或 SET GLOBAL read_only=ON）
[ ] 增量延迟已归零（延迟 < 1s）
[ ] 最终全量校验通过（所有表行数一致）
[ ] 关键业务表数据抽样校验通过
[ ] 反向增量同步链路已配置
[ ] 回退方案已确认
[ ] 业务验证脚本已准备
[ ] 切换窗口已确认
[ ] 相关人员已通知到位
```

### 7.3 切换后验证

```sql
-- 验证目标端租户状态
SELECT
    TENANT_NAME,
    TENANT_TYPE,
    COMPATIBILITY_MODE,
    STATUS
FROM oceanbase.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}';

-- 验证目标端数据量
SELECT
    COUNT(*) AS table_count,
    SUM(TABLE_ROWS) AS total_rows,
    SUM(ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024, 2)) AS total_mb
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('oceanbase', 'mysql', 'information_schema')
  AND TABLE_TYPE = 'BASE TABLE';

-- 验证目标端无异常会话
SELECT
    ID,
    USER,
    HOST,
    DB,
    COMMAND,
    TIME,
    STATE,
    LEFT(INFO, 200) AS query_info
FROM INFORMATION_SCHEMA.PROCESSLIST
WHERE USER NOT IN ('root', 'proxyro')
  AND COMMAND != 'Sleep'
ORDER BY TIME DESC;
```

---

## 八、回退执行

### 8.1 回退执行流程

```text
回退执行步骤：
1. 确认需要回退（业务验证失败或数据异常）
2. 目标端停写（确认无新数据写入）
3. 确认反向增量同步已完成（目标端数据已同步回源端）
4. 执行源端数据恢复确认：
   - 源端数据行数校验
   - 关键业务表数据抽样校验
5. 切换数据源连接 → 源端 MySQL
6. 业务验证（冒烟测试 + 核心业务回归）
7. 回退完成确认
8. 清理目标端迁移对象（可选）
```

### 8.2 回退前必检清单

```text
回退前必检清单：
[ ] 目标端已停写
[ ] 反向增量同步延迟已归零（延迟 < 1s）
[ ] 反向同步数据校验通过
[ ] 源端数据完整性确认
[ ] 回退窗口已确认
[ ] 相关人员已通知到位
```

### 8.3 回退后验证

```sql
-- 验证源端 MySQL 数据完整性
SELECT
    TABLE_SCHEMA,
    COUNT(*) AS table_count,
    SUM(TABLE_ROWS) AS total_rows,
    SUM(ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024, 2)) AS total_mb
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
  AND TABLE_TYPE = 'BASE TABLE'
GROUP BY TABLE_SCHEMA
ORDER BY total_mb DESC;
```

---

## 九、大表迁移策略

| 策略 | 说明 | 适用场景 | 操作方式 |
|------|------|---------|---------|
| 按主键范围分批 | 按主键 ID 范围分段迁移 | 自增主键表 | OMS 大表拆分 + 并行通道 |
| 按分区迁移 | 按分区逐个迁移 | 分区表 | OMS 分区级迁移 |
| 并行通道 | 多表并行 / 单表多分片并行 | 多表或大表 | OMS 并行通道数配置 |
| 限速 | 控制迁移速率避免影响源端 | 源端负载高 | OMS 限速配置 |
| 无主键表处理 | 添加隐藏主键 / 按 ROWID 分批 | 历史遗留无主键表 | 迁移前添加主键，或使用 OBLoader 行级迁移 |

---

## 十、迁移状态输出模板

```text
=== OceanBase MySQL 租户迁移执行报告 ===

## 1. 迁移概述
- 源端：{source_type} {source_host} MySQL {source_version}
- 目标端：OceanBase {target_version} MySQL 租户 {target_tenant}
- 迁移工具：{migration_tool}
- 迁移项目 ID：{project_id}
- 操作类型：{operation_type}
- 执行时间：{execution_time}

## 2. 迁移进度
- 当前阶段：{current_phase}（全量迁移 / 增量同步 / 校验 / 切换 / 回退）
- 进度：{progress}%
- 全量迁移：{full_rows} 行 / {full_size} GB，速率 {rate} MB/s
- 增量同步：延迟 {delay} 秒，已同步 {sync_txns} 事务
- 数据校验：校验 {checked_tables} 张表，通过 {pass_tables} 张

## 3. 迁移状态
- 全量迁移状态：{full_status}
- 增量同步状态：{incremental_status}
- 数据校验状态：{validate_status}
- 切换状态：{cutover_status}

## 4. 异常/告警
{anomalies}

## 5. 后续操作建议
{suggestions}
```

---

## 十一、异常处理
- 源端连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 目标端连接失败时，提示检查网络和租户状态。
- 源端 binlog 配置不满足要求时，提示具体配置项与期望值。
- 无主键表存在时，提示表名与建议处理方式，阻止迁移继续。
- 目标端存在同名对象冲突时，提示冲突对象清单，要求用户确认处理方式。
- 全量迁移失败时，提示检查 OMS 任务日志、源端/目标端资源、网络状况。
- 增量同步延迟过大时，提示检查源端 binlog 产生速率、目标端写入性能、网络带宽。
- 数据校验不一致时，输出不一致明细表，提示处理建议。
- 切换操作须二次确认，确认后执行。
- 回退操作须二次确认，确认后执行。
- 本技能仅做迁移任务管理与状态查询，不执行 DDL/DML 数据操作，单次执行耗时 ≤10s，无第三方依赖、无常驻逻辑。

## 十二、输出格式
- 结构化输出迁移执行报告，包含：
  - 迁移概述（源端/目标端/工具/项目ID）
  - 预检结果（通过/阻塞/告警项）
  - 迁移进度（当前阶段/进度百分比/速率/延迟）
  - 迁移状态（各阶段状态）
  - 数据校验结果（通过/不一致明细）
  - 异常/告警信息
  - 后续操作建议
- 标注租户模式为 MySQL 租户及执行时间