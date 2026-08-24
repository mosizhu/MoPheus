---


name: "db-dm-archive-manage"
description: "达梦归档日志管理技能。核心能力：查询V$ARCHIVED_LOG、V$ARCHIVE_DEST、V$RLOG，监控归档日志生成速率、归档空间使用、保留策略、归档间隙。包含清理策略。适用场景：归档空间治理、归档策略调整、归档间隙排查、归档保留周期管理。禁用场景：不直接执行归档日志删除（需DBA评估）、不修改归档配置。"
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
# 达梦 归档日志管理

查询达梦数据库归档日志状态，监控归档生成速率、空间使用、保留策略与归档间隙，提供清理策略建议。

## 核心能力
- 查询V$ARCHIVED_LOG归档日志状态
- 查询V$ARCHIVE_DEST归档目标
- 查询V$RLOG Redo日志信息
- 监控归档日志生成速率
- 评估归档空间使用与保留策略
- 归档间隙检测与清理策略

## 适用场景
- 归档空间治理
- 归档策略调整
- 归档间隙排查
- 归档保留周期管理
- 备份恢复前的归档链确认

## 禁用场景
- 不直接执行归档日志删除（需DBA评估）
- 不修改归档配置参数
- 不删除WAL/Redo日志文件
- 仅查询与产出清理建议
- 自包含、单一职责

## 查询归档日志状态

```sql
-- 查询归档日志信息
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN
  FROM V$ARCHIVED_LOG
 ORDER BY ARCH_NAME;

-- 查询归档目标配置
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_TIMER_NAME
  FROM V$ARCHIVE_DEST
 ORDER BY ARCH_NAME;

-- 归档类型说明:
-- ARCH_TYPE:
--   TIMELY:  实时归档（数据守护实时同步）
--   ASYNC:   异步归档
--   SYNC:    同步归档
--   LOCAL:   本地归档
--   REMOTE:  远程归档

-- ARCH_STATUS:
--   ACTIVE:  归档活跃（正常）
--   STOPPED: 归档停止（异常）
--   INVALID: 归档无效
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

-- 查询归档LSN差距
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_STATUS,
       ARCH_SAME_LSN AS RECV_LSN,
       ARCH_FLUSH_LSN AS APPLY_LSN,
       (SELECT CUR_LSN FROM V$RLOG) AS CURRENT_LSN,
       (SELECT CUR_LSN FROM V$RLOG) - ARCH_FLUSH_LSN AS GAP
  FROM V$ARCHIVED_LOG
 ORDER BY ARCH_NAME;
```

## 查询归档模式与配置

```sql
-- 查询归档模式
SELECT NAME AS DB_NAME,
       LOG_MODE
  FROM V$DATABASE;
-- LOG_MODE: ARCHIVELOG=归档模式, NOARCHIVELOG=非归档模式

-- 查询归档相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ARCH_INI',
                     'ARCH_FLUSH_BUF',
                     'ARCH_TASK_QNUM',
                     'ARCH_FILE_DUP',
                     'RLOG_SEND_BUF',
                     'RLOG_RECV_BUF',
                     'RLOG_POOL_SIZE',
                     'REDO_BUF_SIZE')
 ORDER BY PARA_NAME;

-- 查询归档文件路径配置
SELECT PARA_NAME,
       PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'ARCH_INI';
```

## 监控归档日志生成速率

```sql
-- 查询归档日志统计（生成速率评估）
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN,
       (SELECT CUR_LSN FROM V$RLOG) - ARCH_FLUSH_LSN AS PENDING_LSN
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC', 'LOCAL');

-- 查询Redo日志空间使用率
SELECT CUR_LSN,
       FILE_LSN,
       FLUSH_LSN,
       FREE_SPACE,
       TOTAL_SPACE,
       ROUND((TOTAL_SPACE - FREE_SPACE) / TOTAL_SPACE * 100, 2) AS REDO_USED_PCT
  FROM V$RLOG;

-- 查询实例运行时间（计算平均速率）
SELECT NAME AS INSTANCE_NAME,
       STARTUP_TIME,
       SYSDATE - STARTUP_TIME AS UPTIME_DAYS
  FROM V$INSTANCE;
```

## 查询归档空间使用

```sql
-- 查询归档目录配置
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST
  FROM V$ARCHIVE_DEST
 WHERE ARCH_TYPE IN ('LOCAL', 'TIMELY', 'ASYNC', 'SYNC')
 ORDER BY ARCH_NAME;

-- 归档空间使用查询（需在OS层执行）
-- 建议命令:
-- du -sh <ARCH_DEST路径>     -- 查看归档目录大小
-- df -h <ARCH_DEST路径>      -- 查看磁盘空间使用
-- find <ARCH_DEST路径> -name "*.arch" | wc -l  -- 归档文件数量
-- find <ARCH_DEST路径> -name "*.arch" -mtime +7 | wc -l  -- 7天以上归档文件数量

-- 查询归档相关IO统计
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME LIKE '%arch%' OR NAME LIKE '%redo%'
 ORDER BY NAME;
```

## 归档间隙检测

```sql
-- 检查归档状态是否正常
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       CASE WHEN ARCH_STATUS = 'ACTIVE' THEN '正常'
            WHEN ARCH_STATUS = 'STOPPED' THEN '停止(需排查)'
            WHEN ARCH_STATUS = 'INVALID' THEN '无效(需修复)'
            ELSE '未知状态'
       END AS STATUS_DESC
  FROM V$ARCHIVED_LOG
 ORDER BY ARCH_NAME;

-- 检查归档LSN是否持续增长
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN,
       ARCH_SAME_LSN - ARCH_FLUSH_LSN AS APPLY_GAP
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC', 'LOCAL');

-- 检查归档目标连通性
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS
  FROM V$ARCHIVE_DEST
 WHERE ARCH_STATUS <> 'ACTIVE';
```

## 归档清理策略建议

```sql
-- 清理策略评估
-- 1. 查询备份集LSN（确定可清理范围）
SELECT BACKUPSET_NAME,
       BACKUP_DATE,
       BACKUP_LSN
  FROM V$BACKUPSET
 WHERE BACKUP_TYPE = 0
 ORDER BY BACKUP_DATE DESC;

-- 2. 评估可清理的归档日志
-- 可清理条件:
-- a. 归档日志LSN < 最近全量备份LSN
-- b. 归档日志已在备库应用完成（数据守护环境）
-- c. 归档日志已超过保留周期

-- 3. 清理命令建议（需DBA确认后执行）
-- 删除指定LSN之前的归档:
-- 在dmadm中执行:
-- SP_ARCHIVE_DELETE_BEFORE_LSN(<target_lsn>);

-- 或在OS层清理过期归档文件:
-- find <ARCH_DEST路径> -name "*.arch" -mtime +30 -exec rm -f {} \;

-- 查询归档保留配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ARCH_INI',
                     'BAK_RESERVE_TIME')
 ORDER BY PARA_NAME;
```

## 归档管理检查清单

1. 确认归档模式为ARCHIVELOG
2. 确认所有归档目标ARCH_STATUS=ACTIVE
3. 确认归档LSN持续增长（非停滞）
4. 确认归档空间充足（磁盘使用率<80%）
5. 确认归档日志无间隙（LSN连续）
6. 确认归档保留策略合理（建议保留7-30天）
7. 确认Redo日志空间充足（REDO_USED_PCT<80%）
8. 定期清理过期归档日志（需确认备份完成后）
9. 数据守护环境下确认备库已应用归档后再清理
