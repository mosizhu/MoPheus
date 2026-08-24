---


name: "db-dm-backup-restore-plan"
description: "达梦备份恢复完整方案技能（只读方案）。核心能力：生成全量+增量+归档日志的备份策略与恢复序列方案，含备份调度、保留策略、PITR步骤、数据一致性校验。适用场景：备份策略制定、灾备方案规划、恢复方案生成。禁用场景：不执行实际备份/恢复操作、不删除备份文件、不修改配置，仅产出方案与步骤。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 备份恢复完整方案

生成达梦数据库全量+增量+归档日志的备份策略与完整恢复序列方案。

## 核心能力
- 备份策略设计（全量+增量+归档日志三级备份）
- 备份调度方案（周期/频率/窗口）
- 保留策略制定（按时间/按数量）
- 恢复序列方案（全量恢复→增量恢复→归档恢复→PITR）
- 数据一致性校验方案
- 备份完整性检查

## 适用场景
- 备份策略制定与优化
- 灾备方案规划
- 恢复方案生成
- 灾备演练前检查

## 禁用场景
- 不执行实际备份/恢复操作
- 不删除备份文件
- 不修改备份配置
- 仅产出方案与步骤

## 操作模板

```sql
-- ========== 1. 当前备份状态评估 ==========
-- 归档模式检查
SELECT NAME, LOG_MODE, OPEN_MODE
  FROM V$DATABASE;

-- 现有备份记录
SELECT BACKUP_ID, BACKUP_TYPE, STATUS, START_TIME, END_TIME,
       BACKUP_PATH, DEVICE_TYPE
  FROM V$BACKUPSET
 ORDER BY START_TIME DESC;

-- 备份类型分布
SELECT BACKUP_TYPE, COUNT(*) AS CNT,
       MAX(START_TIME) AS LATEST,
       MIN(START_TIME) AS EARLIEST
  FROM V$BACKUPSET
 GROUP BY BACKUP_TYPE;

-- ========== 2. 归档日志状态 ==========
-- 归档日志连续性
SELECT SEQUENCE#, ARCHIVED, STATUS,
       FIRST_TIME, COMPLETION_TIME,
       BLOCKS*BLOCK_SIZE/1024/1024 AS SIZE_MB
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 7
 ORDER BY SEQUENCE# DESC;

-- 归档Gap检测
SELECT * FROM V$ARCHIVE_DEST WHERE STATUS <> 'VALID';

-- 归档空间使用
SELECT DEST_NAME, STATUS, TYPE,
       SPACE_USED, SPACE_RECLAIMABLE
  FROM V$ARCHIVE_DEST;

-- ========== 3. 备份策略设计 ==========
-- 推荐备份策略:
-- 全量备份: 每周日凌晨2:00
-- 增量备份: 每天凌晨2:00
-- 归档备份: 每2小时
-- 保留周期: 全量30天, 增量7天, 归档30天

-- 全量备份命令:
-- BACKUP DATABASE FULL
--   TO "full_&date"
--   BACKUPSET "/dm_backup/full_&date"
--   TAG "weekly_full_&date";

-- 增量备份命令:
-- BACKUP DATABASE INCREMENT
--   TO "incr_&date"
--   BACKUPSET "/dm_backup/incr_&date"
--   TAG "daily_incr_&date";

-- 归档日志备份:
-- BACKUP ARCHIVE LOG
--   TO "arch_&date"
--   BACKUPSET "/dm_backup/arch_&date"
--   TAG "arch_&date"
--   DELETE INPUT;

-- ========== 4. 恢复序列方案 ==========
-- 完整恢复步骤:
-- 步骤1: 恢复全量备份
-- RESTORE DATABASE FROM BACKUPSET '/dm_backup/full_xxx';

-- 步骤2: 恢复增量备份（如果有）
-- RESTORE DATABASE FROM BACKUPSET '/dm_backup/incr_xxx';

-- 步骤3: 恢复归档日志
-- RECOVER DATABASE WITH ARCHIVEDLOG '/dm_arch/';

-- 步骤4: 打开数据库
-- ALTER DATABASE OPEN;

-- ========== 5. PITR时间点恢复 ==========
-- PITR恢复步骤:
-- 步骤1: 恢复全量备份
-- RESTORE DATABASE FROM BACKUPSET '/dm_backup/full_xxx';

-- 步骤2: 恢复归档日志到指定时间点
-- RECOVER DATABASE UNTIL TIME '2026-08-15 10:00:00';

-- 步骤3: 以RESETLOGS打开
-- ALTER DATABASE OPEN RESETLOGS;

-- PITR可行性检查
SELECT MIN(COMPLETION_TIME) AS EARLIEST_ARCH,
       MAX(COMPLETION_TIME) AS LATEST_ARCH,
       MAX(START_TIME) AS LATEST_FULL
  FROM V$ARCHIVED_LOG, V$BACKUPSET
 WHERE V$BACKUPSET.BACKUP_TYPE = 'FULL';

-- ========== 6. 备份完整性检查 ==========
-- 备份集验证
-- DMRESCO CHECK BACKUPSET '/dm_backup/full_xxx';

-- 备份空间使用检查
SELECT BACKUP_TYPE,
       COUNT(*) AS SET_COUNT,
       SUM(BLOCKS*BLOCK_SIZE)/1024/1024/1024 AS TOTAL_GB
  FROM V$BACKUPSET
 GROUP BY BACKUP_TYPE;

-- ========== 7. 保留策略配置 ==========
-- 配置备份保留策略
-- RMAN> CONFIGURE RETENTION POLICY TO RECOVERY WINDOW OF 30 DAYS;
-- 或按冗余:
-- RMAN> CONFIGURE RETENTION POLICY TO REDUNDANCY 4;

-- 过期备份检查
-- RMAN> REPORT OBSOLETE;

-- ========== 8. 恢复后验证 ==========
-- 数据库完整性验证
SELECT NAME, OPEN_MODE, DATABASE_ROLE,
       CHECKPOINT_CHANGE#, ARCHIVE_CHANGE#
  FROM V$DATABASE;

-- 关键表数据验证
SELECT OWNER, TABLE_NAME, NUM_ROWS
  FROM DBA_TABLES
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
   AND NUM_ROWS > 0
   AND ROWNUM <= 20;
```

## 备份恢复方案输出

1. **备份策略**：全量/增量/归档三级备份方案
2. **调度计划**：备份时间窗口与频率
3. **恢复序列**：完整恢复步骤与命令
4. **PITR方案**：时间点恢复可行性评估
5. **保留策略**：备份保留周期与清理方案
6. **验证方案**：恢复后数据一致性校验
