---
name: "db-oceanbase-plan-backup-oracle"
description: "OceanBase Oracle 租户备份策略技能。核心能力：备份策略规划设计（全量备份/增量备份/日志归档）、备份目的地配置（NFS/OSS/COS）、备份调度策略（周期/时间窗口）、备份保留策略（冗余/清理）、备份状态监控与校验、备份恢复方案设计。适用场景：OceanBase Oracle 租户备份体系建设、备份策略制定与优化、备份完整性校验、备份恢复演练方案设计。功能限制：本技能仅做备份策略方案设计与查询，不执行实际备份操作、不执行备份恢复操作、不清理备份数据。"
version: "v1.0.0"
tags: db-query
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
  - name: "backup_dest_type"
    type: "string"
    required: false
    default: ""
    desc: "备份目的地类型：NFS / OSS / COS（可选，不填则查询当前配置）"
  - name: "backup_dest_path"
    type: "string"
    required: false
    default: ""
    desc: "备份目的地路径（可选，如 NFS 挂载路径 / OSS bucket / COS bucket）"
  - name: "plan_type"
    type: "string"
    required: false
    default: "full"
    desc: "方案类型：full（完整备份策略，含全量+增量+归档）/ simple（仅全量备份）/ archive_only（仅日志归档）"
support_db: oceanbase-4.x-oracle
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase Oracle 租户备份策略

本技能为只读查询与备份策略方案设计技能，基于 OceanBase 4.x Oracle 租户进行备份策略规划、备份目的地配置、备份调度与保留策略设计、备份状态监控与校验，产出结构化备份策略方案（不执行实际备份操作）。仅适用于 Oracle 租户模式。

---

## 核心能力
- 备份目的地配置：NFS / OSS / COS 备份介质配置方案
- 备份策略规划：全量备份周期、增量备份周期、日志归档策略
- 备份调度策略：备份时间窗口、并发控制、限速配置
- 备份保留策略：冗余策略、自动清理策略、过期策略
- 备份状态查询：当前备份任务状态、历史备份记录、备份进度
- 备份校验：备份完整性校验、备份有效性验证
- 备份恢复方案：基于备份集的恢复方案设计

## 适用场景
- OceanBase Oracle 租户备份体系建设与策略制定
- 备份策略优化（周期调整、保留策略调整、性能优化）
- 备份完整性校验与有效性验证
- 备份恢复演练方案设计
- 备份故障排查与状态诊断
- 备份介质切换（NFS → OSS / COS）
- Oracle 租户特有的备份与恢复需求评估

## 功能限制 / 安全边界
- 不执行实际备份操作（不执行 ALTER SYSTEM BACKUP 等 DDL）
- 不执行备份恢复操作（不执行 RECOVER 等恢复命令）
- 不清理备份数据（不执行 ALTER SYSTEM DELETE BACKUP 等）
- 不修改备份目的地配置（不执行 ALTER SYSTEM SET backup_dest 等）
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x Oracle 租户，MySQL 租户请使用 `db-oceanbase-plan-backup-mysql`

---

## 一、推理框架：备份策略设计链

```
用户提出 OceanBase Oracle 租户备份策略需求
    |
    v
[1] 环境信息采集
    | 租户信息（名称/模式/状态/资源规格）
    | 当前备份配置（备份目的地/备份策略/日志归档）
    | 数据量统计（Schema/表数量/总数据量）
    | 日志量统计（日志盘使用量/日志增速）
    v
[2] 备份需求分析
    | RPO 要求（数据丢失容忍度）
    | RTO 要求（恢复时间目标）
    | 数据量级（全量备份耗时估算）
    | 增量量级（增量备份耗时估算）
    | 日志产生速率（归档间隔）
    | Oracle 租户特有对象（包/序列/同义词/DBLink 等备份一致性）
    v
[3] 备份策略设计
    | 备份目的地规划（NFS/OSS/COS 选型与路径规划）
    | 全量备份策略（周期/时间窗口/并发/限速）
    | 增量备份策略（周期/时间窗口/依赖全量）
    | 日志归档策略（归档间隔/归档并发）
    | 备份保留策略（冗余度/过期清理）
    v
[4] 备份监控与校验
    | 备份任务状态查询
    | 备份进度监控
    | 备份完整性校验
    | 备份有效性验证
    v
[5] 备份恢复方案
    | 基于全量+增量+归档的恢复路径
    | 恢复时间估算
    | 恢复步骤规划
    | Oracle 租户恢复后验证（序列/同义词/DBLink 等）
    v
[6] 产出备份策略方案文档
```

---

## 二、核心采集视图与 SQL

### 2.1 租户基本信息

```sql
-- 租户信息
SELECT
    TENANT_NAME,
    TENANT_TYPE,
    COMPATIBILITY_MODE,
    STATUS,
    CREATE_TIME
FROM SYS.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}';

-- 租户资源规格
SELECT
    t.TENANT_NAME,
    u.ZONE,
    ROUND(u.MAX_CPU, 2) AS max_cpu,
    ROUND(u.MIN_CPU, 2) AS min_cpu,
    ROUND(u.MAX_MEMORY / 1024 / 1024 / 1024, 2) AS max_mem_gb,
    ROUND(u.MAX_DISK_SIZE / 1024 / 1024 / 1024, 2) AS max_disk_gb,
    ROUND(u.LOG_DISK_SIZE / 1024 / 1024 / 1024, 2) AS log_disk_gb
FROM SYS.GV$OB_UNITS u
JOIN SYS.DBA_OB_TENANTS t ON u.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME = '${tenant_name}'
ORDER BY u.ZONE;
```

### 2.2 当前备份配置

```sql
-- 备份目的地配置（Oracle 租户）
SELECT
    TENANT_NAME,
    NAME,
    VALUE
FROM SYS.CDB_OB_BACKUP_PARAMETER
WHERE TENANT_NAME = '${tenant_name}';

-- 备份策略配置（备份路径/日志归档路径）
SELECT
    TENANT_NAME,
    BACKUP_DEST,
    BACKUP_DEST_OPTION,
    LOG_ARCHIVE_DEST,
    LOG_ARCHIVE_DEST_OPTION
FROM SYS.CDB_OB_BACKUP_PARAMETER
WHERE TENANT_NAME = '${tenant_name}';
```

### 2.3 备份任务状态

```sql
-- 当前备份任务
SELECT
    TENANT_NAME,
    JOB_ID,
    BACKUP_TYPE,
    BACKUP_SET_ID,
    STATUS,
    START_TIME,
    END_TIME,
    INPUT_BYTES,
    OUTPUT_BYTES,
    COMPRESSION_RATIO,
    RESULT
FROM SYS.CDB_OB_BACKUP_JOBS
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY START_TIME DESC
  AND ROWNUM <= 20;

-- 备份任务历史
SELECT
    TENANT_NAME,
    TASK_ID,
    JOB_ID,
    BACKUP_SET_ID,
    START_TIME,
    END_TIME,
    STATUS,
    BACKUP_TYPE,
    INPUT_BYTES,
    OUTPUT_BYTES
FROM SYS.CDB_OB_BACKUP_TASK_HISTORY
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY START_TIME DESC
  AND ROWNUM <= 50;
```

### 2.4 备份集信息

```sql
-- 备份集列表
SELECT
    TENANT_NAME,
    BACKUP_SET_ID,
    BACKUP_TYPE,
    STATUS,
    START_TIME,
    COMPLETION_TIME,
    INPUT_BYTES,
    OUTPUT_BYTES,
    COMPRESSION_RATIO,
    ENCRYPTION_MODE,
    ELAPSED_SECONDS,
    RESULT
FROM SYS.CDB_OB_BACKUP_SET_FILES
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY BACKUP_SET_ID DESC
  AND ROWNUM <= 20;
```

### 2.5 日志归档状态

```sql
-- 日志归档状态
SELECT
    TENANT_NAME,
    DEST_ID,
    STATUS,
    START_SCN,
    CHECKPOINT_SCN,
    COMPATIBLE,
    ROUND(INPUT_BYTES / 1024 / 1024 / 1024, 2) AS input_gb,
    ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb,
    COMPRESSION_RATIO,
    START_TIME,
    CHECKPOINT_TIME
FROM SYS.CDB_OB_ARCHIVE_LOG
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY START_TIME DESC;

-- 日志归档历史
SELECT
    TENANT_NAME,
    DEST_ID,
    ROUND_ID,
    STATUS,
    START_SCN,
    END_SCN,
    START_TIME,
    COMPLETION_TIME,
    ROUND(INPUT_BYTES / 1024 / 1024 / 1024, 2) AS input_gb,
    ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb
FROM SYS.CDB_OB_ARCHIVE_LOG_HISTORY
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY START_TIME DESC
  AND ROWNUM <= 20;
```

### 2.6 备份清理策略

```sql
-- 备份清理参数
SELECT
    TENANT_NAME,
    NAME,
    VALUE
FROM SYS.CDB_OB_BACKUP_DELETE_POLICY
WHERE TENANT_NAME = '${tenant_name}';

-- 备份过期策略
SELECT
    TENANT_NAME,
    NAME,
    VALUE
FROM SYS.CDB_OB_BACKUP_STORAGE_INFO
WHERE TENANT_NAME = '${tenant_name}';
```

### 2.7 数据量统计

```sql
-- 业务 Schema 数据量
SELECT
    OWNER,
    OBJECT_TYPE,
    COUNT(*) AS object_count
FROM SYS.DBA_OBJECTS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
  AND OBJECT_TYPE IN ('TABLE', 'INDEX', 'VIEW', 'PACKAGE', 'PROCEDURE', 'FUNCTION', 'TRIGGER', 'SEQUENCE', 'SYNONYM')
GROUP BY OWNER, OBJECT_TYPE
ORDER BY OWNER, object_count DESC;

-- 表数据量统计
SELECT
    OWNER,
    COUNT(*) AS table_count,
    SUM(NUM_ROWS) AS total_rows,
    ROUND(SUM(BYTES) / 1024 / 1024 / 1024, 2) AS total_gb
FROM SYS.DBA_TABLES t
LEFT JOIN SYS.DBA_SEGMENTS s
    ON t.OWNER = s.OWNER AND t.TABLE_NAME = s.SEGMENT_NAME AND s.SEGMENT_TYPE = 'TABLE'
WHERE t.OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
GROUP BY OWNER
ORDER BY total_gb DESC NULLS LAST;
```

---

## 三、备份策略设计

### 3.1 备份目的地配置

#### NFS 备份

```sql
-- 设置 NFS 备份目的地（需在 sys 租户执行）
ALTER SYSTEM SET backup_dest = 'file:///data/backup/${tenant_name}';

-- 设置备份选项（可选：限速、并发、压缩算法）
ALTER SYSTEM SET backup_dest_option = 'backup_copies=3&log_archive_piece_switch_interval=1d';
```

#### OSS 备份

```sql
-- 设置 OSS 备份目的地
ALTER SYSTEM SET backup_dest = 'oss://${bucket_name}/${backup_path}?host=${oss_endpoint}&access_id=${access_key}&access_key=${secret_key}';

-- 设置备份选项
ALTER SYSTEM SET backup_dest_option = 'backup_copies=3&log_archive_piece_switch_interval=1d';
```

#### COS 备份

```sql
-- 设置 COS 备份目的地
ALTER SYSTEM SET backup_dest = 'cos://${bucket_name}/${backup_path}?host=${cos_endpoint}&access_id=${secret_id}&access_key=${secret_key}&appid=${appid}';

-- 设置备份选项
ALTER SYSTEM SET backup_dest_option = 'backup_copies=3&log_archive_piece_switch_interval=1d';
```

#### 备份目的地配置参数说明

| 参数 | 说明 | 默认值 | 建议值 |
|------|------|--------|--------|
| backup_copies | 备份副本数 | 1 | 生产建议 3 |
| log_archive_piece_switch_interval | 日志归档切分间隔 | 1d | 1d（按天切分） |
| backup_recovery_window | 备份恢复窗口 | 0（不限制） | 7d / 14d / 30d |
| auto_delete_obsolete | 是否自动清理过期备份 | 0 | 1（开启） |
| ha_high_thread_score | 备份高优先级线程数 | 0 | 2-4 |
| log_archive_concurrency | 日志归档并发度 | 1 | 1-4 |
| backup_concurrency | 备份并发度 | 1 | 1-4 |

### 3.2 备份策略选型对比

| 策略 | 全量备份 | 增量备份 | 日志归档 | 适用场景 |
|------|---------|---------|---------|---------|
| 标准策略 | 每周 1 次 | 每天 1 次 | 持续归档 | 通用生产环境 |
| 高频策略 | 每天 1 次 | 小时级 | 持续归档 | 高 RPO 要求 |
| 低频策略 | 每月 1 次 | 每周 1 次 | 持续归档 | 测试/开发环境 |
| 归档优先 | 每周 1 次 | 无 | 持续归档 | 增量数据量小、日志归档可满足 RPO |

### 3.3 备份策略配置模板

#### 标准生产备份策略

```sql
-- 1. 配置备份目的地（sys 租户或该租户内执行）
ALTER SYSTEM SET backup_dest = '${backup_dest}';

-- 2. 开启日志归档
ALTER SYSTEM ARCHIVELOG;

-- 3. 配置备份保留策略（保留 7 天备份恢复窗口，自动清理过期备份）
ALTER SYSTEM SET backup_dest_option = 'backup_copies=3&backup_recovery_window=7d&auto_delete_obsolete=1&log_archive_piece_switch_interval=1d';

-- 4. 配置日志归档目的地
ALTER SYSTEM SET log_archive_dest = '${log_archive_dest}';

-- 5. 开启日志归档
ALTER SYSTEM ARCHIVELOG;
```

#### 备份调度建议

```text
全量备份（FULL BACKUP）：
  - 周期：每周日凌晨 02:00（业务低峰期）
  - 并发度：backup_concurrency=4
  - 限速：不限制（低峰期）

增量备份（INCREMENTAL BACKUP）：
  - 周期：每周一至周六凌晨 02:00
  - 并发度：backup_concurrency=2
  - 依赖：基于最近一次全量备份

日志归档（ARCHIVE LOG）：
  - 持续归档，log_archive_concurrency=2
  - 切分间隔：1d（每天一个归档文件）
```

### 3.4 Oracle 租户备份策略注意事项

| 注意事项 | 说明 | 建议 |
|----------|------|------|
| 序列（SEQUENCE）一致性 | 备份恢复后序列值可能跳号 | 恢复后校对序列当前值 |
| 同义词（SYNONYM） | 备份包含同义词定义 | 恢复后验证同义词有效性 |
| DBLink | 备份不包含 DBLink 外部连接 | 恢复后需手动重新创建 DBLink |
| 包/存储过程/函数 | 备份包含 PL/SQL 对象 | 恢复后验证编译状态 |
| 物化视图 | 备份包含物化视图定义 | 恢复后需手动刷新 |
| 字符集 | 确保备份与恢复字符集一致 | 统一使用 AL32UTF8 |

### 3.5 备份策略参数速查

```sql
-- 查看备份相关参数
SELECT NAME, VALUE FROM SYS.GV$OB_PARAMETERS WHERE NAME LIKE '%backup%';

-- 查看日志归档相关参数
SELECT NAME, VALUE FROM SYS.GV$OB_PARAMETERS WHERE NAME LIKE '%log_archive%';

-- 查看备份恢复窗口
SELECT NAME, VALUE FROM SYS.GV$OB_PARAMETERS WHERE NAME LIKE '%recovery_window%';
```

---

## 四、备份状态监控

### 4.1 备份任务监控

```sql
-- 当前正在执行的备份任务
SELECT
    TENANT_NAME,
    JOB_ID,
    BACKUP_TYPE,
    STATUS,
    START_TIME,
    ROUND((SYSDATE - START_TIME) * 24 * 3600) AS elapsed_seconds,
    ROUND(INPUT_BYTES / 1024 / 1024 / 1024, 2) AS input_gb,
    ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb,
    ROUND(COMPRESSION_RATIO, 2) AS compression_ratio
FROM SYS.CDB_OB_BACKUP_JOBS
WHERE STATUS = 'DOING'
ORDER BY START_TIME DESC;

-- 最近 24 小时备份任务
SELECT
    TENANT_NAME,
    JOB_ID,
    BACKUP_TYPE,
    STATUS,
    START_TIME,
    END_TIME,
    ROUND((END_TIME - START_TIME) * 24 * 3600) AS duration_seconds,
    ROUND(INPUT_BYTES / 1024 / 1024 / 1024, 2) AS input_gb,
    ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb,
    RESULT
FROM SYS.CDB_OB_BACKUP_JOBS
WHERE START_TIME >= SYSDATE - 1
ORDER BY START_TIME DESC;
```

### 4.2 日志归档监控

```sql
-- 日志归档状态
SELECT
    TENANT_NAME,
    DEST_ID,
    STATUS,
    START_TIME,
    CHECKPOINT_TIME,
    ROUND((SYSDATE - CHECKPOINT_TIME) * 24 * 3600) AS delay_seconds,
    ROUND(INPUT_BYTES / 1024 / 1024 / 1024, 2) AS input_gb,
    ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb
FROM SYS.CDB_OB_ARCHIVE_LOG
WHERE STATUS = 'DOING';

-- 日志归档延迟检查（延迟 > 10 分钟告警）
SELECT
    TENANT_NAME,
    DEST_ID,
    STATUS,
    START_TIME,
    CHECKPOINT_TIME,
    ROUND((SYSDATE - CHECKPOINT_TIME) * 24 * 3600) AS delay_seconds
FROM SYS.CDB_OB_ARCHIVE_LOG
WHERE (SYSDATE - CHECKPOINT_TIME) * 24 * 3600 > 600;
```

### 4.3 备份成功率统计

```sql
-- 最近 30 天备份成功率
SELECT
    TENANT_NAME,
    BACKUP_TYPE,
    COUNT(*) AS total_count,
    SUM(CASE WHEN STATUS = 'COMPLETED' AND RESULT = 0 THEN 1 ELSE 0 END) AS success_count,
    ROUND(SUM(CASE WHEN STATUS = 'COMPLETED' AND RESULT = 0 THEN 1 ELSE 0 END) / COUNT(*) * 100, 2) AS success_rate
FROM SYS.CDB_OB_BACKUP_JOBS
WHERE START_TIME >= SYSDATE - 30
GROUP BY TENANT_NAME, BACKUP_TYPE
ORDER BY TENANT_NAME, BACKUP_TYPE;
```

### 4.4 备份空间占用

```sql
-- 备份集空间占用
SELECT
    TENANT_NAME,
    BACKUP_TYPE,
    COUNT(*) AS backup_count,
    ROUND(SUM(OUTPUT_BYTES) / 1024 / 1024 / 1024, 2) AS total_gb,
    ROUND(AVG(OUTPUT_BYTES) / 1024 / 1024 / 1024, 2) AS avg_gb,
    MAX(COMPLETION_TIME) AS latest_backup_time
FROM SYS.CDB_OB_BACKUP_SET_FILES
WHERE COMPLETION_TIME >= SYSDATE - 30
GROUP BY TENANT_NAME, BACKUP_TYPE
ORDER BY TENANT_NAME, BACKUP_TYPE;
```

---

## 五、备份校验

### 5.1 备份完整性校验

```sql
-- 检查备份集是否完整
SELECT
    TENANT_NAME,
    BACKUP_SET_ID,
    BACKUP_TYPE,
    STATUS,
    RESULT,
    COMPLETION_TIME,
    CASE
        WHEN STATUS = 'COMPLETED' AND RESULT = 0 THEN 'ok'
        WHEN STATUS = 'COMPLETED' AND RESULT != 0 THEN 'failed'
        WHEN STATUS = 'DOING' THEN 'in_progress'
        ELSE 'warning'
    END AS health_status
FROM SYS.CDB_OB_BACKUP_SET_FILES
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY BACKUP_SET_ID DESC
  AND ROWNUM <= 10;

-- 检查日志归档连续性
SELECT
    TENANT_NAME,
    ROUND_ID,
    STATUS,
    START_SCN,
    END_SCN,
    START_TIME,
    COMPLETION_TIME,
    CASE
        WHEN STATUS = 'COMPLETED' THEN 'ok'
        ELSE 'warning'
    END AS health_status
FROM SYS.CDB_OB_ARCHIVE_LOG_HISTORY
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY ROUND_ID DESC
  AND ROWNUM <= 10;
```

### 5.2 备份有效性校验

```sql
-- 通过 CDB_OB_BACKUP_TASK_HISTORY 检查备份任务详情
SELECT
    TENANT_NAME,
    TASK_ID,
    BACKUP_SET_ID,
    BACKUP_TYPE,
    STATUS,
    START_TIME,
    END_TIME,
    ROUND((END_TIME - START_TIME) * 24 * 3600) AS duration_seconds,
    ROUND(INPUT_BYTES / 1024 / 1024, 2) AS input_mb,
    ROUND(OUTPUT_BYTES / 1024 / 1024, 2) AS output_mb,
    RESULT,
    RESULT_MESSAGE
FROM SYS.CDB_OB_BACKUP_TASK_HISTORY
WHERE TENANT_NAME = '${tenant_name}'
  AND STATUS != 'COMPLETED'
ORDER BY START_TIME DESC
  AND ROWNUM <= 20;
```

### 5.3 备份校验清单

```text
备份完整性检查:
[ ] 最近一次全量备份状态为 COMPLETED（RESULT=0）
[ ] 最近一次增量备份状态为 COMPLETED（RESULT=0）
[ ] 日志归档连续无中断（ROUND_ID 连续）
[ ] 备份集文件数量与预期一致

备份时效性检查:
[ ] 最近全量备份在 7 天内
[ ] 最近增量备份在 24 小时内
[ ] 日志归档延迟 < 10 分钟

备份空间检查:
[ ] 备份存储空间使用率 < 80%
[ ] 备份保留策略已启用（auto_delete_obsolete=1）
[ ] 备份恢复窗口已配置（backup_recovery_window）

Oracle 租户特有检查:
[ ] 序列（SEQUENCE）当前值已记录
[ ] 同义词（SYNONYM）定义已备份
[ ] DBLink 列表已记录（恢复后需重新创建）
[ ] PL/SQL 对象编译状态正常
```

---

## 六、备份恢复方案

### 6.1 恢复路径规划

```
数据恢复路径：
  全量备份（FULL） → 增量备份（INCREMENTAL） → 日志归档（ARCHIVE LOG） → 目标时间点

恢复步骤：
[1] 确认目标恢复时间点（SCN / TIMESTAMP）
[2] 确认所需备份集：全量备份集 + 增量备份集 + 日志归档
[3] 执行物理恢复（RESTORE）：
    ALTER SYSTEM RESTORE ${tenant_name} FROM '${backup_dest}'
      UNTIL SCN = ${target_scn};
[4] 执行日志恢复（RECOVER）：
    ALTER SYSTEM RECOVER TENANT ${tenant_name}
      UNTIL SCN = ${target_scn};
[5] 恢复后验证：
    - 数据完整性校验
    - 序列值校对（调整序列当前值）
    - 同义词有效性验证
    - DBLink 重新创建（如需要）
    - PL/SQL 对象编译状态验证
    - 业务功能验证
```

### 6.2 恢复时间估算

```text
恢复时间估算公式：
  RTO ≈ 全量传输时间 + 增量传输时间 + 日志回放时间

全量传输时间：
  = 全量备份大小(GB) / 传输速率(GB/h)
  ≈ 500GB / 50GB/h = 10h

增量传输时间：
  = 增量备份大小(GB) / 传输速率(GB/h)
  ≈ 50GB / 50GB/h = 1h

日志回放时间：
  = 日志量(GB) / 回放速率(GB/h)
  ≈ 20GB / 10GB/h = 2h

总 RTO ≈ 10h + 1h + 2h = 13h
```

### 6.3 恢复方案模板

```sql
-- 查询可用的恢复路径
-- 1. 查找目标时间点之前最近的全量备份
SELECT
    BACKUP_SET_ID,
    COMPLETION_TIME,
    ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb
FROM SYS.CDB_OB_BACKUP_SET_FILES
WHERE TENANT_NAME = '${tenant_name}'
  AND BACKUP_TYPE = 'FULL'
  AND STATUS = 'COMPLETED'
  AND RESULT = 0
  AND COMPLETION_TIME <= TO_TIMESTAMP('${target_time}', 'YYYY-MM-DD HH24:MI:SS')
ORDER BY COMPLETION_TIME DESC
  AND ROWNUM = 1;

-- 2. 查找该全量备份之后的所有增量备份
SELECT
    BACKUP_SET_ID,
    COMPLETION_TIME,
    ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb
FROM SYS.CDB_OB_BACKUP_SET_FILES
WHERE TENANT_NAME = '${tenant_name}'
  AND BACKUP_TYPE = 'INCREMENTAL'
  AND STATUS = 'COMPLETED'
  AND RESULT = 0
  AND COMPLETION_TIME > TO_TIMESTAMP('${full_backup_time}', 'YYYY-MM-DD HH24:MI:SS')
  AND COMPLETION_TIME <= TO_TIMESTAMP('${target_time}', 'YYYY-MM-DD HH24:MI:SS')
ORDER BY COMPLETION_TIME;

-- 3. 查找对应的日志归档
SELECT
    ROUND_ID,
    START_SCN,
    END_SCN,
    START_TIME,
    COMPLETION_TIME,
    ROUND(OUTPUT_BYTES / 1024 / 1024 / 1024, 2) AS output_gb
FROM SYS.CDB_OB_ARCHIVE_LOG_HISTORY
WHERE TENANT_NAME = '${tenant_name}'
  AND STATUS = 'COMPLETED'
  AND END_SCN >= ${full_backup_end_scn}
  AND START_SCN <= ${target_scn}
ORDER BY ROUND_ID;
```

### 6.4 Oracle 租户恢复后验证 SQL

```sql
-- 序列值校对
SELECT
    SEQUENCE_OWNER,
    SEQUENCE_NAME,
    LAST_NUMBER
FROM SYS.DBA_SEQUENCES
WHERE SEQUENCE_OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
ORDER BY SEQUENCE_OWNER, SEQUENCE_NAME;

-- 同义词有效性验证
SELECT
    OWNER,
    SYNONYM_NAME,
    TABLE_OWNER,
    TABLE_NAME,
    DB_LINK
FROM SYS.DBA_SYNONYMS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
ORDER BY OWNER, SYNONYM_NAME;

-- PL/SQL 对象编译状态
SELECT
    OWNER,
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS
FROM SYS.DBA_OBJECTS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
  AND OBJECT_TYPE IN ('PACKAGE', 'PACKAGE BODY', 'PROCEDURE', 'FUNCTION', 'TRIGGER', 'TYPE', 'TYPE BODY')
ORDER BY OWNER, OBJECT_TYPE, OBJECT_NAME;
```

---

## 七、备份策略输出模板

```text
# OceanBase Oracle 租户备份策略方案

## 1. 环境概况
- 集群：{cluster_name}
- 租户：{tenant_name}（Oracle 模式）
- 数据量：{total_data_gb} GB，{table_count} 张表
- 日志量：{daily_log_gb} GB/天
- Schema 数：{schema_count}
- 评估时间：{assessment_time}

## 2. 备份需求
| 指标 | 要求 | 说明 |
|------|------|------|
| RPO | {rpo} | 数据丢失容忍度（如 ＜ 30 分钟） |
| RTO | {rto} | 恢复时间目标（如 ＜ 2 小时） |
| 备份保留期 | {retention_days} 天 | 备份可恢复窗口 |
| 备份介质 | {backup_dest_type} | NFS / OSS / COS |

## 3. 备份目的地配置
- 类型：{backup_dest_type}
- 路径：{backup_dest_path}
- 副本数：{backup_copies}
- 日志归档路径：{log_archive_dest}

## 4. 备份策略
### 全量备份
- 周期：{full_backup_frequency}
- 时间窗口：{full_backup_window}
- 并发度：{full_backup_concurrency}
- 预计耗时：{full_backup_estimated_duration}

### 增量备份
- 周期：{incremental_backup_frequency}
- 时间窗口：{incremental_backup_window}
- 并发度：{incremental_backup_concurrency}
- 预计耗时：{incremental_backup_estimated_duration}

### 日志归档
- 模式：持续归档
- 并发度：{log_archive_concurrency}
- 切分间隔：{piece_switch_interval}

## 5. 备份保留策略
- 恢复窗口：{backup_recovery_window}
- 自动清理：{auto_delete_obsolete}
- 副本数：{backup_copies}

## 6. Oracle 租户备份注意事项
| 项目 | 处理方式 | 说明 |
|------|---------|------|
| 序列（SEQUENCE） | 记录当前值，恢复后校对 | 避免序列值跳号 |
| 同义词（SYNONYM） | 自动备份定义 | 恢复后验证有效性 |
| DBLink | 记录列表，恢复后重建 | 外部连接不自动恢复 |
| PL/SQL 对象 | 自动备份 | 恢复后验证编译状态 |
| 物化视图 | 备份定义 | 恢复后需手动刷新 |

## 7. 备份监控
| 监控项 | 阈值 | 告警级别 |
|--------|------|---------|
| 全量备份失败 | 连续 2 次 | 严重 |
| 增量备份失败 | 连续 2 次 | 严重 |
| 日志归档延迟 | > 10 分钟 | 警告 |
| 备份空间使用率 | > 80% | 警告 |
| 最近备份超过 | 24 小时 | 警告 |

## 8. 恢复方案
- 恢复路径：全量（{full_backup_set_id}）→ 增量（{incremental_count} 个）→ 日志归档（{archive_count} 个）
- 预计恢复时间：{estimated_rto}
- 恢复步骤：{restore_steps}
- 恢复后验证：序列校对、同义词验证、DBLink 重建、PL/SQL 编译验证

## 9. 备份校验清单
{backup_checklist}
```

---

## 八、异常处理
- 备份视图不存在时，提示确认版本兼容性（需 OceanBase 4.x Oracle 租户）。
- 租户不存在或非 Oracle 模式时，提示用户确认租户名和模式。
- 备份任务查询无结果时，提示确认备份是否已开启（backup_dest 是否已配置）。
- 日志归档查询无结果时，提示确认 ARCHIVELOG 是否已开启。
- 使用 Oracle 模式视图时注意 `ROWNUM` 限制（Oracle 模式不支持 LIMIT），所有查询已使用 `ROWNUM` 替代。
- 本技能仅做只读查询与方案设计，不执行任何备份/恢复/清理操作，单次执行耗时 ≤10s，无第三方依赖、无常驻逻辑。

## 九、输出格式
- 结构化输出备份策略方案，包含：
  - 环境概况（租户信息/数据量/日志量/Schema 统计）
  - 备份需求分析（RPO/RTO/保留期）
  - 备份目的地配置方案
  - 备份策略详情（全量/增量/归档 周期/窗口/并发/预估耗时）
  - Oracle 租户特有注意事项（序列/同义词/DBLink/PL 对象）
  - 备份保留策略
  - 备份监控指标与告警阈值
  - 备份恢复方案（含 Oracle 租户恢复后验证）
  - 备份校验清单
- 标注租户模式为 Oracle 租户及评估时间