---


name: "db-dm-disaster-recovery"
description: "达梦灾难恢复方案技能（只读方案）。核心能力：数据守护切换恢复方案、备份恢复序列（全量+增量+归档）、跨机房容灾恢复、PITR时间点恢复方案、RTO/RPO评估。适用场景：灾难恢复方案制定、容灾切换预案、数据恢复方案。禁用场景：不实际执行恢复、不执行切换、不修改配置，仅产出方案与步骤。"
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
# 达梦 灾难恢复方案

生成数据守护切换恢复、备份恢复、跨机房容灾恢复与PITR时间点恢复的完整方案。

## 核心能力
- 数据守护切换恢复方案（主库故障切换到备库）
- 备份恢复序列方案（全量+增量+归档日志恢复）
- 跨机房容灾恢复方案
- PITR时间点恢复方案
- RTO/RPO评估与SLA差距分析
- 恢复后数据一致性校验方案

## 适用场景
- 灾难恢复方案制定
- 容灾切换预案准备
- 数据恢复方案规划
- 灾备演练方案设计

## 禁用场景
- 不实际执行恢复操作
- 不执行容灾切换
- 不修改集群配置
- 仅产出方案与步骤

## 恢复场景分类

| 场景 | RTO目标 | 恢复方式 | 数据损失 |
|------|---------|----------|----------|
| 主库故障(有备库) | <5min | 数据守护切换 | 0(同步)/少量 |
| 主库故障(无备库) | 数小时 | 备份+归档恢复 | 取决于备份 |
| 数据误删 | 变数 | PITR恢复 | 恢复到误删前 |
| 机房故障 | <30min | 异地备库切换 | 少量(异步) |

## 操作模板

```sql
-- ========== 1. 数据守护状态评估 ==========
-- 主备角色与状态
SELECT NAME, INSTANCE_NAME, STATUS$, MODE$, DATABASE_ROLE
  FROM V$INSTANCE;

-- 守护进程状态
SELECT WATCHER_ID, STATUS, DW_TYPE, DW_MODE,
       INST_OGUID, INST_STATUS
  FROM V$DMWATCHER;

-- MAL链路状态
SELECT MAL_NAME, SOURCE_SITE, DEST_SITE, LINK_STATUS
  FROM V$DMMAL_INFO;

-- RLOG同步状态
SELECT * FROM V$RLOG;

-- ========== 2. 备份可用性评估 ==========
-- 最近备份记录
SELECT BACKUP_ID, BACKUP_TYPE, STATUS, START_TIME, END_TIME,
       BACKUP_PATH
  FROM V$BACKUPSET
 ORDER BY START_TIME DESC;

-- 备份类型分布
SELECT BACKUP_TYPE, COUNT(*) AS CNT,
       MAX(START_TIME) AS LATEST
  FROM V$BACKUPSET
 GROUP BY BACKUP_TYPE;

-- ========== 3. 归档日志评估 ==========
-- 归档日志连续性检查
SELECT SEQUENCE#, ARCHIVED, STATUS, COMPLETION_TIME,
       FIRST_TIME, NEXT_TIME
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 7
 ORDER BY SEQUENCE# DESC;

-- 归档Gap检测
SELECT * FROM V$ARCHIVE_DEST WHERE STATUS <> 'VALID';

-- ========== 4. PITR可行性评估 ==========
-- 恢复目标时间检查
SELECT MIN(COMPLETION_TIME) AS EARLIEST_ARCH,
       MAX(COMPLETION_TIME) AS LATEST_ARCH
  FROM V$ARCHIVED_LOG;

-- 最近全量备份时间
SELECT MAX(START_TIME) AS LATEST_FULL_BACKUP
  FROM V$BACKUPSET
 WHERE BACKUP_TYPE = 'FULL';

-- ========== 5. 恢复方案生成 ==========
-- 方案A: 数据守护切换恢复
-- 1. 确认主库故障且不可恢复
-- 2. 检查备库同步状态（V$RLOG确认LSN追平）
-- 3. 停止守护进程: dmwatcher stop
-- 4. 备库接管: ALTER DATABASE SWITCHOVER TO PRIMARY;
-- 5. 修改应用连接到新主库
-- 6. 故障主库恢复后作为备库重新加入

-- 方案B: 备份恢复方案
-- 1. 恢复全量备份: RESTORE DATABASE FROM BACKUPSET '/dm_backup/full_xxx';
-- 2. 恢复增量备份: RESTORE DATABASE FROM BACKUPSET '/dm_backup/incr_xxx';
-- 3. 恢复归档日志: RECOVER DATABASE WITH ARCHIVEDLOG '/dm_arch/';
-- 4. 打开数据库: ALTER DATABASE OPEN;

-- 方案C: PITR时间点恢复
-- 1. 恢复全量备份
-- 2. 恢复归档日志到指定时间点:
--    RECOVER DATABASE UNTIL TIME '2026-08-15 10:00:00';
-- 3. 以RESETLOGS方式打开:
--    ALTER DATABASE OPEN RESETLOGS;

-- ========== 6. 恢复后验证 ==========
-- 数据库完整性检查
SELECT NAME, OPEN_MODE, DATABASE_ROLE,
       CHECKPOINT_CHANGE#, ARCHIVE_CHANGE#
  FROM V$DATABASE;

-- 数据一致性检查
SELECT OWNER, TABLE_NAME, NUM_ROWS
  FROM DBA_TABLES
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
   AND ROWNUM <= 20;
```

## 恢复方案输出

输出完整灾难恢复方案，包含：
1. **恢复场景判定**：基于故障类型选择恢复策略
2. **恢复前置检查**：备份可用性、归档连续性
3. **恢复步骤序列**：按步骤执行的命令清单
4. **数据一致性校验**：恢复后验证方案
5. **RTO/RPO评估**：预期恢复时间与数据损失
