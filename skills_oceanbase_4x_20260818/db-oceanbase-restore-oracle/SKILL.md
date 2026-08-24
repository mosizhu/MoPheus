---
name: "db-oceanbase-restore-oracle"
description: "OceanBase Oracle 租户恢复执行技能（高危）。核心能力：物理恢复执行（ALTER SYSTEM RESTORE TENANT）、恢复与日志重做（ALTER SYSTEM RECOVER TENANT）、恢复前预检（备份集与归档日志可用性校验、Oracle 特有对象状态记录）、恢复进度跟踪与状态查询、恢复后校验（租户状态/数据完整性/Oracle 特有对象校验）。适用场景：OceanBase Oracle 租户全量恢复、PITR 时间点恢复、灾备切换恢复、数据误删恢复。功能限制：恢复为高危操作，执行前须二次确认；恢复过程会覆盖目标租户数据，不可逆；DBLink 不包含在备份中，恢复后需手动重建；不执行备份操作、不清理备份数据、不修改备份目的地配置；恢复为异步任务，命令执行后需通过查询视图确认完成状态。"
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
    desc: "目标 Oracle 租户名（待恢复租户）"
  - name: "restore_type"
    type: "string"
    required: true
    default: ""
    desc: "恢复类型：full（全量恢复）/ pitr（时间点恢复）/ recover（仅日志重做）"
  - name: "restore_timestamp"
    type: "string"
    required: false
    default: ""
    desc: "PITR 恢复目标时间点（格式：YYYY-MM-DD HH24:MI:SS，仅 pitr 类型必填）"
  - name: "source_backup_set_id"
    type: "string"
    required: false
    default: ""
    desc: "指定源备份集 ID（可选，不指定则使用最近一次全量备份）"
  - name: "description"
    type: "string"
    required: false
    default: ""
    desc: "恢复操作描述信息（可选，便于识别恢复任务用途）"
support_db: oceanbase-4.x-oracle
safe_level: "modify"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase Oracle 租户恢复执行

本技能为 OceanBase 4.x Oracle 租户提供恢复执行能力，支持全量物理恢复、PITR 时间点恢复、日志重做操作。恢复为高危操作，执行前须通过预检校验与二次确认。仅适用于 Oracle 租户模式。

---

## 核心能力
- 物理恢复执行：`ALTER SYSTEM RESTORE TENANT`（全量恢复 / PITR 恢复）
- 日志重做恢复：`ALTER SYSTEM RECOVER TENANT`（仅回放日志归档）
- 恢复前预检：备份集可用性校验、归档日志连续性检查、PITR 时间点可行性评估、Oracle 特有对象状态记录
- 恢复进度跟踪：恢复任务状态查询、恢复进度百分比、恢复阶段识别
- 恢复后校验：租户状态确认、恢复时间点验证、数据完整性抽样检查、Oracle 特有对象（序列/PL/SQL/DBLink）校验

## 适用场景
- OceanBase Oracle 租户全量物理恢复（从备份集恢复整个租户）
- PITR 时间点恢复（恢复到指定时间点）
- 灾备切换场景下的租户恢复
- 数据误删后的紧急恢复
- 恢复任务执行、进度跟踪与完成确认
- Oracle 租户特有对象（序列/同义词/PL/SQL/DBLink）恢复后校验

## 功能限制 / 安全边界
- 本技能为 modify 安全等级（tags: db-ops），高危操作，执行恢复 DDL 命令
- **恢复操作不可逆**：执行恢复会覆盖目标租户数据，必须二次确认
- 恢复命令为异步执行，命令返回成功仅表示任务已提交，需通过视图查询确认完成
- 恢复前必须确认目标租户处于非运行状态或无业务访问
- 全量恢复前须确认备份集存在且状态为 COMPLETED
- PITR 恢复前须确认备份集 + 归档日志覆盖目标时间点
- DBLink 不包含在备份中，恢复后需手动重建，恢复前记录 DBLink 列表
- 序列（SEQUENCE）恢复后需校对当前值
- PL/SQL 对象恢复后需验证编译状态
- 不执行备份操作（`ALTER SYSTEM BACKUP`）
- 不清理备份数据（`ALTER SYSTEM DELETE BACKUP`）
- 不修改备份目的地配置（`ALTER SYSTEM SET backup_dest`）
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x Oracle 租户，MySQL 租户请使用 `db-oceanbase-restore-mysql`

---

## 一、推理框架：恢复执行链

```
用户提出 OceanBase Oracle 租户恢复需求
    |
    v
[1] 恢复需求确认
    | 恢复类型：full（全量恢复）/ pitr（PITR 恢复）/ recover（日志重做）
    | 恢复目标：租户名 / 目标时间点
    | 恢复原因：灾备切换 / 数据误删 / 演练
    v
[2] 恢复前预检
    | 目标租户状态检查（是否存在、是否可恢复、Oracle 模式确认）
    | 备份集可用性校验（全量备份是否存在且 COMPLETED）
    | 归档日志连续性检查（是否覆盖所需时间范围）
    | PITR 时间点可行性评估（T_backup ≤ T_target ≤ T_current）
    | 备份目的地配置检查（restore 需读取 backup_dest）
    | Oracle 特有对象状态记录（DBLink 列表、序列当前值）
    v
[3] 二次确认（高危操作）
    | 确认恢复类型、目标租户、目标时间点
    | 提示数据覆盖风险 + Oracle 特有对象（DBLink 需重建）风险
    | 用户明确授权后执行
    v
[4] 执行恢复命令
    | 全量恢复：ALTER SYSTEM RESTORE TENANT ... FROM ...
    | PITR 恢复：ALTER SYSTEM RESTORE TENANT ... UNTIL TIME ...
    | 日志重做：ALTER SYSTEM RECOVER TENANT ...
    v
[5] 恢复进度跟踪
    | 查询 CDB_OB_RESTORE_PROGRESS 确认进度
    | 查询 CDB_OB_RESTORE_HISTORY 确认历史
    | 识别恢复阶段（restore / post_check / upgrade）
    v
[6] 恢复后校验
    | 租户状态确认（NORMAL）
    | 恢复时间点验证
    | 数据完整性抽样检查
    | Oracle 特有对象校验（序列当前值 / PL/SQL 编译状态 / DBLink 重建提醒）
    v
[7] 产出恢复执行报告
```

---

## 二、恢复前预检

### 2.1 目标租户状态检查

```sql
-- 确认目标租户是否存在及当前状态（Oracle 模式）
SELECT
    TENANT_NAME,
    TENANT_TYPE,
    COMPATIBILITY_MODE,
    STATUS,
    TENANT_ROLE
FROM SYS.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}'
  AND COMPATIBILITY_MODE = 'ORACLE';
```

### 2.2 备份集可用性校验

```sql
-- 检查最近一次成功的全量备份（使用 ROWNUM 分页）
SELECT *
FROM (
    SELECT
        BACKUP_SET_ID,
        BACKUP_TYPE,
        STATUS,
        RESULT,
        COMPLETION_TIME,
        ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb
    FROM SYS.CDB_OB_BACKUP_SET_FILES
    WHERE TENANT_NAME = '${tenant_name}'
      AND BACKUP_TYPE = 'FULL'
      AND STATUS = 'COMPLETED'
      AND RESULT = 0
    ORDER BY BACKUP_SET_ID DESC
) WHERE ROWNUM <= 5;
```

### 2.3 指定备份集详情校验

```sql
-- 校验指定备份集是否存在且可用
SELECT
    BACKUP_SET_ID,
    BACKUP_TYPE,
    STATUS,
    RESULT,
    COMPLETION_TIME,
    ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb,
    INPUT_BYTES,
    COMPRESSION_RATIO
FROM SYS.CDB_OB_BACKUP_SET_FILES
WHERE TENANT_NAME = '${tenant_name}'
  AND BACKUP_SET_ID = ${source_backup_set_id}
  AND STATUS = 'COMPLETED'
  AND RESULT = 0;
```

### 2.4 归档日志连续性检查

```sql
-- 检查归档日志是否覆盖所需时间范围
SELECT
    TENANT_NAME,
    DEST_ID,
    STATUS,
    START_TIME,
    CHECKPOINT_TIME,
    CHECKPOINT_SCN
FROM SYS.CDB_OB_ARCHIVE_LOG
WHERE TENANT_NAME = '${tenant_name}'
  AND STATUS = 'DOING'
ORDER BY START_TIME DESC;
```

### 2.5 PITR 时间点可行性评估

```sql
-- 确认备份时间点与目标恢复时间点的关系
SELECT
    (SELECT MAX(COMPLETION_TIME)
     FROM SYS.CDB_OB_BACKUP_SET_FILES
     WHERE TENANT_NAME = '${tenant_name}'
       AND BACKUP_TYPE = 'FULL'
       AND STATUS = 'COMPLETED'
       AND RESULT = 0) AS latest_backup_time,
    (SELECT MAX(CHECKPOINT_TIME)
     FROM SYS.CDB_OB_ARCHIVE_LOG
     WHERE TENANT_NAME = '${tenant_name}') AS latest_archive_time,
    TO_TIMESTAMP('${restore_timestamp}', 'YYYY-MM-DD HH24:MI:SS') AS target_restore_time
FROM DUAL;
```

### 2.6 备份目的地配置检查

```sql
-- 检查备份目的地和归档目的地配置
SELECT
    TENANT_NAME,
    NAME,
    VALUE
FROM SYS.CDB_OB_BACKUP_PARAMETER
WHERE TENANT_NAME = '${tenant_name}'
  AND NAME IN ('backup_dest', 'log_archive_dest', 'log_restore_source');
```

### 2.7 Oracle 租户特有对象检查（恢复前记录）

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

-- 记录序列当前值（恢复后需校对）
SELECT
    SEQUENCE_OWNER,
    SEQUENCE_NAME,
    LAST_NUMBER
FROM SYS.DBA_SEQUENCES
WHERE SEQUENCE_OWNER NOT IN ('SYS', 'SYSTEM')
ORDER BY SEQUENCE_OWNER, SEQUENCE_NAME;

-- 记录无效 PL/SQL 对象（恢复后对比）
SELECT
    OWNER,
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS
FROM SYS.DBA_OBJECTS
WHERE STATUS = 'INVALID'
  AND OWNER NOT IN ('SYS', 'SYSTEM')
ORDER BY OWNER, OBJECT_TYPE, OBJECT_NAME;
```

---

## 三、恢复执行命令

### 3.1 全量物理恢复

```sql
-- 全量恢复（使用最近一次全量备份，异步任务）
ALTER SYSTEM RESTORE TENANT '${tenant_name}'
  FROM '${backup_dest}';
```

使用指定备份集的全量恢复：

```sql
-- 指定备份集 ID 的全量恢复
ALTER SYSTEM RESTORE TENANT '${tenant_name}'
  FROM '${backup_dest}'
  WITH 'backup_set_id=${source_backup_set_id}';
```

### 3.2 PITR 时间点恢复

```sql
-- PITR 恢复到指定时间点（异步任务）
ALTER SYSTEM RESTORE TENANT '${tenant_name}'
  FROM '${backup_dest}'
  UNTIL TIME = '${restore_timestamp}';
```

使用指定备份集 + PITR：

```sql
-- 指定备份集 + 时间点恢复
ALTER SYSTEM RESTORE TENANT '${tenant_name}'
  FROM '${backup_dest}'
  WITH 'backup_set_id=${source_backup_set_id}'
  UNTIL TIME = '${restore_timestamp}';
```

### 3.3 日志重做恢复（仅回放归档日志）

```sql
-- 仅回放日志归档（适用于已恢复全量备份后的增量恢复）
ALTER SYSTEM RECOVER TENANT '${tenant_name}'
  FROM '${backup_dest}';
```

PITR 日志重做：

```sql
-- 日志重做到指定时间点
ALTER SYSTEM RECOVER TENANT '${tenant_name}'
  FROM '${backup_dest}'
  UNTIL TIME = '${restore_timestamp}';
```

### 3.4 取消恢复

```sql
-- 取消正在进行的恢复任务
ALTER SYSTEM CANCEL RESTORE TENANT '${tenant_name}';
```

---

## 四、恢复进度跟踪

### 4.1 恢复进度查询

```sql
-- 查询当前恢复进度（按阶段展示，使用 ROWNUM）
SELECT *
FROM (
    SELECT
        TENANT_NAME,
        JOB_ID,
        RESTORE_SCN,
        RESTORE_SCN_DISPLAY,
        STATUS,
        RESTORE_TYPE,
        CURRENT_PROGRESS,
        TOTAL_PROGRESS,
        ROUND(CURRENT_PROGRESS / NULLIF(TOTAL_PROGRESS, 0) * 100, 2) AS progress_pct,
        PHASE,
        START_TIME,
        CURRENT_TS
    FROM SYS.CDB_OB_RESTORE_PROGRESS
    WHERE TENANT_NAME = '${tenant_name}'
    ORDER BY START_TIME DESC
) WHERE ROWNUM = 1;
```

### 4.2 恢复历史记录

```sql
-- 查询恢复历史记录（使用 ROWNUM 分页）
SELECT *
FROM (
    SELECT
        TENANT_NAME,
        JOB_ID,
        RESTORE_TYPE,
        STATUS,
        RESULT,
        RESULT_MESSAGE,
        START_TIME,
        END_TIME,
        ROUND((END_TIME - START_TIME) * 24 * 3600) AS duration_seconds,
        ROUND(RESTORE_SIZE / 1024 / 1024 / 1024, 2) AS restore_gb
    FROM SYS.CDB_OB_RESTORE_HISTORY
    WHERE TENANT_NAME = '${tenant_name}'
    ORDER BY START_TIME DESC
) WHERE ROWNUM <= 10;
```

### 4.3 恢复阶段说明

| 阶段 | 含义 | 说明 |
|------|------|------|
| RESTORE | 数据恢复阶段 | 从备份集恢复数据文件，耗时最长 |
| POST_CHECK | 恢复后校验 | 校验数据完整性、索引一致性 |
| UPGRADE | 版本升级 | 如备份集版本低于当前版本，自动升级 |
| DONE | 完成 | 恢复任务全部完成 |
| FAILED | 失败 | 恢复失败，需排查原因 |

---

## 五、恢复后校验

### 5.1 租户状态确认

```sql
-- 确认恢复后租户状态为 NORMAL
SELECT
    TENANT_NAME,
    TENANT_TYPE,
    COMPATIBILITY_MODE,
    STATUS,
    TENANT_ROLE
FROM SYS.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}';
```

### 5.2 恢复时间点验证

```sql
-- 验证恢复到的 SCN 时间点
SELECT
    TENANT_NAME,
    MAX(RESTORE_SCN) AS recovered_scn,
    RESTORE_SCN_DISPLAY
FROM SYS.CDB_OB_RESTORE_HISTORY
WHERE TENANT_NAME = '${tenant_name}'
  AND STATUS = 'SUCCESS'
  AND RESULT = 0
GROUP BY TENANT_NAME, RESTORE_SCN_DISPLAY;
```

### 5.3 数据完整性校验

```sql
-- 抽样检查关键表行数（Oracle 模式使用 DBA_TABLES）
SELECT *
FROM (
    SELECT
        OWNER,
        TABLE_NAME,
        NUM_ROWS,
        ROUND(BYTES / 1024 / 1024 / 1024, 2) AS data_gb
    FROM SYS.DBA_TABLES
    WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
    ORDER BY BYTES DESC NULLS LAST
) WHERE ROWNUM <= 20;

-- 检查各 Schema 对象数量
SELECT
    OWNER,
    COUNT(*) AS object_count
FROM SYS.DBA_OBJECTS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
GROUP BY OWNER
ORDER BY object_count DESC;
```

### 5.4 Oracle 特有对象恢复后校验

```sql
-- 检查序列当前值（与恢复前记录对比）
SELECT
    SEQUENCE_OWNER,
    SEQUENCE_NAME,
    LAST_NUMBER
FROM SYS.DBA_SEQUENCES
WHERE SEQUENCE_OWNER NOT IN ('SYS', 'SYSTEM')
ORDER BY SEQUENCE_OWNER, SEQUENCE_NAME;

-- 检查 PL/SQL 对象编译状态
SELECT
    OWNER,
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS
FROM SYS.DBA_OBJECTS
WHERE STATUS = 'INVALID'
  AND OWNER NOT IN ('SYS', 'SYSTEM')
ORDER BY OWNER, OBJECT_TYPE, OBJECT_NAME;

-- 检查 DBLink 是否存在（恢复后需手动重建）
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

## 六、恢复执行输出模板

```text
# OceanBase Oracle 租户恢复执行报告

## 1. 租户信息
- 租户：{tenant_name}（Oracle 模式）
- 执行时间：{execution_time}

## 2. 恢复操作
- 恢复类型：{restore_type}（全量恢复 / PITR 恢复 / 日志重做）
- 目标时间点：{restore_timestamp}（PITR 场景）
- 源备份集 ID：{source_backup_set_id}
- 备份目的地：{backup_dest}
- 恢复描述：{description}
- 执行命令：{executed_command}

## 3. 预检结果
- 备份集状态：{backup_set_status}（可用 / 不可用）
- 备份集完成时间：{backup_completion_time}
- 归档日志覆盖：{archive_log_coverage}（覆盖 / 不覆盖 / 部分覆盖）
- PITR 可行性：{pitr_feasibility}（可行 / 不可行）
- 备份集大小：{backup_size_gb} GB
- 恢复前 DBLink 数量：{dblink_count}（恢复后需手动重建）

## 4. 恢复进度
- 当前阶段：{phase}（RESTORE / POST_CHECK / UPGRADE / DONE）
- 进度：{progress_pct}%
- 恢复数据量：{restore_gb} GB
- 已耗时：{duration_seconds} 秒

## 5. 恢复结果
- 最终状态：{final_status}（成功 / 失败）
- 恢复的 SCN：{restore_scn}
- 恢复时间点：{restore_scn_display}
- 总耗时：{total_duration_seconds} 秒

## 6. 校验结果
- 租户状态：{tenant_status}（NORMAL / 异常）
- 数据完整性：{data_integrity}（通过 / 异常）
- 关键表数量：{table_count}
- 总数据量：{total_data_gb} GB
- 序列当前值：已校对（通过 / 需调整）
- PL/SQL 无效对象：{invalid_object_count}（恢复前 {before_count} / 恢复后 {after_count}）
- DBLink 状态：{dblink_status}（需手动重建 / 已重建）

## 7. Oracle 租户特别提醒
- DBLink 不包含在备份中，恢复后需手动重建，恢复前 DBLink 列表已记录
- 序列（SEQUENCE）当前值已记录，恢复后请校对并调整
- PL/SQL 对象编译状态已检查，如有无效对象请重新编译
- 同义词（SYNONYM）和目录对象（DIRECTORY）恢复后需验证

## 8. 后续操作建议
- 恢复完成后立即进行一次全量备份
- 手动重建 DBLink（参考恢复前记录的 DBLink 列表）
- 校对序列当前值，按需调整
- 重新编译无效 PL/SQL 对象
- 验证业务功能是否正常
```

---

## 七、异常处理
- 租户不存在或非 Oracle 模式时，提示用户确认租户名和模式。
- 备份集不存在或状态非 COMPLETED 时，提示确认备份集 ID 或先执行备份。
- 归档日志不连续时，提示 PITR 不可行，建议使用全量恢复。
- PITR 目标时间点超出归档日志覆盖范围时，提示可用的时间范围。
- 恢复任务执行失败时，查询 `SYS.CDB_OB_RESTORE_HISTORY` 中的 `RESULT_MESSAGE` 获取详细错误信息。
- 恢复过程中不可中断，取消恢复需使用 `ALTER SYSTEM CANCEL RESTORE`。
- 恢复为异步任务，命令返回成功仅表示任务已提交，不代表恢复已完成。
- 如有正在进行的恢复任务，提示等待当前任务完成后再发起新恢复。
- 使用 Oracle 模式视图时注意 `ROWNUM` 限制（Oracle 模式不支持 LIMIT），所有需要分页的查询已使用 `ROWNUM` 替代。
- DBLink 不包含在备份中，恢复后需手动重建，恢复前已记录 DBLink 列表。
- 序列（SEQUENCE）恢复后当前值可能与实际使用值不一致，需校对调整。
- 本技能仅执行恢复操作，不执行备份/清理/配置修改，单次执行耗时 ≤10s（不含恢复任务本身耗时），无第三方依赖、无常驻逻辑。

## 八、输出格式
- 结构化输出恢复执行报告，包含：
  - 租户信息与执行时间
  - 恢复操作详情（类型/时间点/备份集/命令）
  - 预检结果（备份集/归档日志/PITR 可行性/DBLink 记录）
  - 恢复进度跟踪（阶段/百分比/数据量/耗时）
  - 恢复结果（状态/SCN/时间点）
  - 校验结果（租户状态/数据完整性/序列/PL/SQL/DBLink）
  - Oracle 租户特别提醒
  - 后续操作建议（备份/重建 DBLink/校对序列/编译 PL/SQL）
- 标注租户模式为 Oracle 租户及执行时间