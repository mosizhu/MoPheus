---


name: "db-dm-backup-check"
description: "达梦备份状态检查技能。核心能力：查询备份历史（V$BACKUPSET）、归档日志状态、备份文件列表，检查备份类型（全量/增量）、备份完整性、保留策略。适用场景：备份完整性校验、恢复方案评估、备份策略查询、灾备演练前检查。禁用场景：不执行实际备份操作、不执行实际恢复操作、不删除备份文件。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦数据库实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦 备份状态检查

检查达梦数据库备份历史、归档日志状态与备份文件列表，评估备份完整性与保留策略。

## 核心能力
- 查询V$BACKUPSET备份历史
- 查询归档日志状态
- 检查备份类型（全量/增量/日志）
- 评估备份完整性
- 评估保留策略合理性

## 适用场景
- 备份完整性校验
- 恢复方案评估
- 备份策略查询
- 灾备演练前检查

## 禁用场景
- 不执行实际备份操作
- 不执行实际恢复操作
- 不删除备份文件
- 不修改备份配置
- 自包含、单一职责

## 查询备份历史

```sql
-- 查询备份集列表
SELECT BACKUPSET_NAME,
       BACKUPSET_PATH,
       DEVICE_TYPE,
       BACKUP_TYPE,
       BACKUP_LEVEL,
       BACKUP_DATE,
       BACKUP_LSN,
       BACKUP_SIZE/1024/1024 AS SIZE_MB
  FROM V$BACKUPSET
 ORDER BY BACKUP_DATE DESC;

-- 备份类型说明:
-- BACKUP_TYPE: 0=全量备份, 1=增量备份, 2=日志备份
-- BACKUP_LEVEL: 0=联机备份, 1=脱机备份
-- DEVICE_TYPE: 0=磁盘, 1=磁带

-- 查询最近一次全量备份
SELECT BACKUPSET_NAME,
       BACKUPSET_PATH,
       BACKUP_DATE,
       BACKUP_LSN
  FROM V$BACKUPSET
 WHERE BACKUP_TYPE = 0
 ORDER BY BACKUP_DATE DESC;

-- 查询最近一次增量备份
SELECT BACKUPSET_NAME,
       BACKUPSET_PATH,
       BACKUP_DATE,
       BACKUP_LSN
  FROM V$BACKUPSET
 WHERE BACKUP_TYPE = 1
 ORDER BY BACKUP_DATE DESC;
```

## 查询备份配置

```sql
-- 查询备份相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('BAK_PATH',
                     'BAK_USE_AP',
                     'BAK_RESERVE_TIME',
                     'BAK_POLICY',
                     'BACKUP_PATH',
                     'BLOB_BACKUP_THRESHOLD',
                     'TRACE_PATH')
 ORDER BY PARA_NAME;

-- 查询归档配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ARCH_INI',
                     'ARCH_FLUSH_BUF',
                     'ARCH_TASK_QNUM',
                     'ARCH_FILE_DUP')
 ORDER BY PARA_NAME;

-- 查询归档模式
SELECT NAME AS DB_NAME,
       LOG_MODE
  FROM V$DATABASE;
-- LOG_MODE: ARCHIVELOG=归档模式, NOARCHIVELOG=非归档模式
```

## 查询归档日志状态

```sql
-- 查询归档日志列表
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN
  FROM V$ARCHIVED_LOG
 ORDER BY ARCH_NAME;

-- 查询归档目标状态
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS
  FROM V$ARCHIVE_DEST
 ORDER BY ARCH_NAME;

-- ARCH_STATUS说明:
-- ACTIVE:  归档活跃
-- STOPPED: 归档停止
-- INVALID: 归档无效
```

## 查询RLOG与LSN状态

```sql
-- 查询Redo日志信息
SELECT CUR_LSN,
       FILE_LSN,
       FLUSH_LSN,
       CLSN AS CKPT_LSN,
       FREE_SPACE,
       TOTAL_SPACE
  FROM V$RLOG;

-- 查询数据库角色与模式
SELECT NAME AS DB_NAME,
       OPEN_MODE,
       DATABASE_ROLE,
       LOG_MODE
  FROM V$DATABASE;
```

## 评估备份完整性

```sql
-- 检查是否有全量备份
SELECT COUNT(*) AS FULL_BACKUP_COUNT
  FROM V$BACKUPSET
 WHERE BACKUP_TYPE = 0;

-- 检查最近全量备份时间
SELECT MAX(BACKUP_DATE) AS LAST_FULL_BACKUP,
       SYSDATE - MAX(BACKUP_DATE) AS DAYS_SINCE_LAST
  FROM V$BACKUPSET
 WHERE BACKUP_TYPE = 0;

-- 检查增量备份频率
SELECT MAX(BACKUP_DATE) AS LAST_INCR_BACKUP,
       SYSDATE - MAX(BACKUP_DATE) AS DAYS_SINCE_LAST
  FROM V$BACKUPSET
 WHERE BACKUP_TYPE = 1;

-- 检查备份LSN连续性
SELECT BACKUPSET_NAME,
       BACKUP_TYPE,
       BACKUP_DATE,
       BACKUP_LSN,
       LAG(BACKUP_LSN) OVER (ORDER BY BACKUP_DATE) AS PREV_LSN,
       BACKUP_LSN - LAG(BACKUP_LSN) OVER (ORDER BY BACKUP_DATE) AS LSN_GAP
  FROM V$BACKUPSET
 ORDER BY BACKUP_DATE;
```

## 备份策略检查清单

1. 确认归档模式为ARCHIVELOG
2. 确认存在有效的全量备份
3. 确认最近全量备份在合理时间范围内（建议<=7天）
4. 确认增量备份频率合理（建议每日）
5. 确认备份LSN连续无缺口
6. 确认归档日志状态为ACTIVE
7. 确认备份路径可用（BAK_PATH）
8. 确认备份保留策略合理（BAK_RESERVE_TIME）
