---
name: "db-oceanbase-backup-oracle"
description: "OceanBase Oracle 租户备份执行技能。核心能力：执行全量备份、执行增量备份、开启/关闭日志归档、备份前置检查、备份后校验。适用场景：OceanBase Oracle 租户手动执行备份任务、备份调度编排、应急备份。功能限制：仅执行备份操作，不执行备份恢复、不清理备份数据、不修改备份目的地配置；备份为异步任务，命令执行后需通过查询视图确认完成状态。"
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
    desc: "目标 Oracle 租户名"
  - name: "backup_type"
    type: "string"
    required: true
    default: ""
    desc: "备份类型：full（全量备份）/ incremental（增量备份）/ archivelog（开启日志归档）/ noarchivelog（关闭日志归档）"
  - name: "description"
    type: "string"
    required: false
    default: ""
    desc: "备份描述信息（可选，便于识别备份集用途）"
support_db: oceanbase-4.x-oracle
safe_level: "ddl"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase Oracle 租户备份执行

本技能为 OceanBase 4.x Oracle 租户提供备份执行能力，支持全量备份、增量备份、日志归档的开启与关闭操作。执行备份命令后，提供状态查询 SQL 用于确认备份任务是否完成。仅适用于 Oracle 租户模式。

---

## 核心能力
- 全量备份执行：`ALTER SYSTEM BACKUP TENANT`
- 增量备份执行：`ALTER SYSTEM BACKUP INCREMENTAL TENANT`
- 日志归档管理：开启归档（`ALTER SYSTEM ARCHIVELOG`）/ 关闭归档（`ALTER SYSTEM NOARCHIVELOG`）
- 备份前置检查：确认备份目的地配置、日志归档状态、当前备份任务状态、Oracle 特有对象状态
- 备份后校验：备份任务状态查询、备份集完整性校验、备份进度跟踪

## 适用场景
- 手动执行 OceanBase Oracle 租户的全量/增量备份
- 开启或关闭日志归档
- 备份调度编排（在定时任务中执行备份命令）
- 业务变更前/后的应急备份
- 备份任务执行与状态跟踪
- Oracle 租户特有对象（序列/同义词/PL/SQL 等）备份保障

## 功能限制 / 安全边界
- 本技能为 ddl 安全等级（tags: db-ops），执行备份 DDL 命令
- 备份命令为异步执行，命令返回成功仅表示任务已提交，需通过视图查询确认完成
- 不执行备份恢复操作（`ALTER SYSTEM RESTORE` / `ALTER SYSTEM RECOVER`）
- 不清理备份数据（`ALTER SYSTEM DELETE BACKUP`）
- 不修改备份目的地配置（`ALTER SYSTEM SET backup_dest`）
- 增量备份依赖最近一次全量备份，若全量备份不存在则增量备份失败
- 日志归档依赖 backup_dest 和 log_archive_dest 已正确配置
- DBLink 不包含在备份中，恢复后需手动重建
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x Oracle 租户，MySQL 租户请使用 `db-oceanbase-backup-mysql`

---

## 一、推理框架：备份执行链

```
用户提出 OceanBase Oracle 租户备份执行需求
    |
    v
[1] 备份前置检查
    | 租户存在性检查（Oracle 模式）
    | 备份目的地配置检查（backup_dest 是否已设置）
    | 日志归档状态检查（ARCHIVELOG 是否已开启）
    | 当前备份任务状态检查（是否有正在进行的备份）
    | 全量备份存在性检查（增量备份前置条件）
    | Oracle 特有对象状态检查（DBLink 列表记录）
    v
[2] 确认备份参数
    | 备份类型：full / incremental / archivelog / noarchivelog
    | 备份描述：description（可选）
    v
[3] 执行备份命令
    | 全量备份：ALTER SYSTEM BACKUP TENANT ${tenant_name};
    | 增量备份：ALTER SYSTEM BACKUP INCREMENTAL TENANT ${tenant_name};
    | 开启归档：ALTER SYSTEM ARCHIVELOG;
    | 关闭归档：ALTER SYSTEM NOARCHIVELOG;
    v
[4] 备份状态跟踪
    | 查询 CDB_OB_BACKUP_JOBS 确认备份任务状态
    | 查询 CDB_OB_BACKUP_SET_FILES 确认备份集生成
    | 查询 CDB_OB_ARCHIVE_LOG 确认日志归档状态
    v
[5] 备份后校验
    | 备份集完整性校验
    | 备份任务结果确认
    | Oracle 特有对象备份状态记录
    v
[6] 产出备份执行报告
```

---

## 二、备份前置检查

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

### 2.2 备份目的地配置检查

```sql
-- 检查备份目的地是否已配置
SELECT
    TENANT_NAME,
    NAME,
    VALUE
FROM SYS.CDB_OB_BACKUP_PARAMETER
WHERE TENANT_NAME = '${tenant_name}'
  AND NAME IN ('backup_dest', 'log_archive_dest');
```

### 2.3 日志归档状态检查

```sql
-- 检查日志归档是否已开启
SELECT
    TENANT_NAME,
    LOG_MODE
FROM SYS.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}';
```

### 2.4 当前备份任务状态检查

```sql
-- 检查是否有正在执行的备份任务
SELECT
    TENANT_NAME,
    JOB_ID,
    BACKUP_TYPE,
    STATUS,
    START_TIME
FROM SYS.CDB_OB_BACKUP_JOBS
WHERE TENANT_NAME = '${tenant_name}'
  AND STATUS = 'DOING';
```

### 2.5 全量备份存在性检查（增量备份前置条件）

```sql
-- 确认最近一次成功的全量备份
SELECT
    BACKUP_SET_ID,
    BACKUP_TYPE,
    STATUS,
    COMPLETION_TIME,
    RESULT
FROM SYS.CDB_OB_BACKUP_SET_FILES
WHERE TENANT_NAME = '${tenant_name}'
  AND BACKUP_TYPE = 'FULL'
  AND STATUS = 'COMPLETED'
  AND RESULT = 0
ORDER BY COMPLETION_TIME DESC
  AND ROWNUM = 1;
```

### 2.6 Oracle 租户特有对象检查（DBLink 记录）

```sql
-- 记录当前 DBLink 列表（恢复后需手动重建）
SELECT
    OWNER,
    DB_LINK,
    USERNAME,
    HOST,
    CREATED
FROM SYS.DBA_DB_LINKS
ORDER BY OWNER, DB_LINK;
```

---

## 三、备份执行命令

### 3.1 全量备份

```sql
-- 执行全量备份（异步任务，命令返回成功仅表示任务已提交）
ALTER SYSTEM BACKUP TENANT '${tenant_name}';
```

备选形式（指定备份描述）：

```sql
-- 带描述的全量备份
ALTER SYSTEM BACKUP TENANT '${tenant_name}'
  WITH DESCRIPTION '${description}';
```

### 3.2 增量备份

```sql
-- 执行增量备份（需先存在全量备份，否则失败）
ALTER SYSTEM BACKUP INCREMENTAL TENANT '${tenant_name}';
```

备选形式（指定备份描述）：

```sql
-- 带描述的增量备份
ALTER SYSTEM BACKUP INCREMENTAL TENANT '${tenant_name}'
  WITH DESCRIPTION '${description}';
```

### 3.3 开启日志归档

```sql
-- 开启日志归档（需先配置 backup_dest 和 log_archive_dest）
ALTER SYSTEM ARCHIVELOG;
```

### 3.4 关闭日志归档

```sql
-- 关闭日志归档
ALTER SYSTEM NOARCHIVELOG;
```

---

## 四、备份状态跟踪

### 4.1 最近备份任务状态

```sql
-- 查询最近备份任务（使用 ROWNUM 分页，Oracle 模式不支持 LIMIT）
SELECT *
FROM (
    SELECT
        TENANT_NAME,
        JOB_ID,
        BACKUP_TYPE,
        BACKUP_SET_ID,
        STATUS,
        START_TIME,
        END_TIME,
        RESULT,
        ROUND(INPUT_BYTES / 1024 / 1024 / 1024, 2) AS input_gb,
        ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb,
        ROUND(COMPRESSION_RATIO, 2) AS compression_ratio
    FROM SYS.CDB_OB_BACKUP_JOBS
    WHERE TENANT_NAME = '${tenant_name}'
    ORDER BY START_TIME DESC
) WHERE ROWNUM <= 10;
```

### 4.2 备份集结果确认

```sql
-- 查询最近备份集信息
SELECT *
FROM (
    SELECT
        TENANT_NAME,
        BACKUP_SET_ID,
        BACKUP_TYPE,
        STATUS,
        COMPLETION_TIME,
        RESULT,
        ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb
    FROM SYS.CDB_OB_BACKUP_SET_FILES
    WHERE TENANT_NAME = '${tenant_name}'
    ORDER BY BACKUP_SET_ID DESC
) WHERE ROWNUM <= 5;
```

### 4.3 日志归档状态确认

```sql
-- 查询日志归档状态
SELECT
    TENANT_NAME,
    DEST_ID,
    STATUS,
    START_TIME,
    CHECKPOINT_TIME,
    CHECKPOINT_SCN
FROM SYS.CDB_OB_ARCHIVE_LOG
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY START_TIME DESC;
```

---

## 五、备份后校验

### 5.1 备份完整性校验

```sql
-- 检查最新备份集状态
SELECT *
FROM (
    SELECT
        TENANT_NAME,
        BACKUP_SET_ID,
        BACKUP_TYPE,
        STATUS,
        RESULT,
        COMPLETION_TIME,
        CASE
            WHEN STATUS = 'COMPLETED' AND RESULT = 0 THEN '成功'
            WHEN STATUS = 'COMPLETED' AND RESULT != 0 THEN '失败'
            WHEN STATUS = 'DOING' THEN '进行中'
            ELSE '异常'
        END AS health_status
    FROM SYS.CDB_OB_BACKUP_SET_FILES
    WHERE TENANT_NAME = '${tenant_name}'
    ORDER BY BACKUP_SET_ID DESC
) WHERE ROWNUM = 1;
```

### 5.2 备份任务详细结果

```sql
-- 检查备份任务执行详情
SELECT *
FROM (
    SELECT
        TENANT_NAME,
        TASK_ID,
        JOB_ID,
        BACKUP_SET_ID,
        BACKUP_TYPE,
        STATUS,
        RESULT,
        RESULT_MESSAGE,
        START_TIME,
        END_TIME,
        ROUND((END_TIME - START_TIME) * 24 * 3600) AS duration_seconds,
        ROUND(INPUT_BYTES / 1024 / 1024 / 1024, 2) AS input_gb,
        ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb
    FROM SYS.CDB_OB_BACKUP_TASK_HISTORY
    WHERE TENANT_NAME = '${tenant_name}'
    ORDER BY START_TIME DESC
) WHERE ROWNUM <= 5;
```

---

## 六、备份执行输出模板

```text
# OceanBase Oracle 租户备份执行报告

## 1. 租户信息
- 租户：{tenant_name}（Oracle 模式）
- 执行时间：{execution_time}

## 2. 备份操作
- 备份类型：{backup_type}（全量备份 / 增量备份 / 开启归档 / 关闭归档）
- 备份描述：{description}
- 执行命令：{executed_command}

## 3. 执行结果
- 命令执行状态：{command_status}（提交成功 / 失败）
- 备份任务 ID：{job_id}
- 备份集 ID：{backup_set_id}

## 4. 备份状态
- 当前状态：{status}（进行中 / 已完成 / 失败）
- 输入数据量：{input_gb} GB
- 输出数据量：{output_gb} GB
- 压缩比：{compression_ratio}

## 5. Oracle 租户特别提醒
- DBLink 不包含在备份中，当前 DBLink 列表已记录，恢复后需手动重建
- 序列（SEQUENCE）备份后建议记录当前值，恢复后需校对
- PL/SQL 对象编译状态恢复后需验证

## 6. 后续操作建议
- 备份任务异步执行，建议通过以下 SQL 持续跟踪状态：
  SELECT * FROM SYS.CDB_OB_BACKUP_JOBS WHERE JOB_ID = {job_id};
- 备份完成后，建议执行备份完整性校验
- 记录备份集 ID 用于后续恢复操作
```

---

## 七、异常处理
- 租户不存在或非 Oracle 模式时，提示用户确认租户名和模式。
- `backup_dest` 未配置时，提示先配置备份目的地（可使用 `db-oceanbase-plan-backup-oracle` 技能规划）。
- 全量备份不存在时（增量备份前置条件），提示先执行全量备份。
- 已有备份任务正在执行时，提示等待当前任务完成后再发起新备份。
- 日志归档开启前需确保 `log_archive_dest` 已配置。
- 备份命令为异步执行，命令返回成功仅表示任务已提交，不代表备份已完成。
- 使用 Oracle 模式视图时注意 `ROWNUM` 限制（Oracle 模式不支持 LIMIT），所有需要分页的查询已使用 `ROWNUM` 替代。
- DBLink 不包含在备份中，恢复后需手动重建，执行备份时已记录 DBLink 列表。
- 本技能仅执行备份操作，不执行恢复/清理/配置修改，单次执行耗时 ≤10s，无第三方依赖、无常驻逻辑。

## 八、输出格式
- 结构化输出备份执行报告，包含：
  - 租户信息与执行时间
  - 备份操作详情（类型/命令/描述）
  - 执行结果（命令状态/任务 ID/备份集 ID）
  - 备份状态跟踪（当前进度/数据量/压缩比）
  - Oracle 租户特别提醒（DBLink / 序列 / PL/SQL 对象）
  - 后续操作建议（状态轮询 SQL / 校验建议）
- 标注租户模式为 Oracle 租户及执行时间