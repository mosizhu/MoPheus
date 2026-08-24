---


name: "db-dm-backup-plan"
description: "达梦备份执行方案技能（只读方案）。核心能力：根据备份类型生成dmbackup/RMAN兼容物理备份或逻辑导出方案、前置检查、校验步骤与恢复演练建议。适用场景：全量/增量物理备份方案、逻辑导出方案、备份校验。禁用场景：不实际执行备份操作、不删除备份文件；仅生成方案与步骤。"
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
# 达梦 备份执行方案

根据备份类型生成达梦数据库标准备份执行方案，包含物理备份与逻辑导出方案、前置检查、校验步骤。

## 核心能力
- 生成全量/增量物理备份方案（dmbackup）
- 生成逻辑导出方案（dexp/dimp）
- 前置检查：归档状态、磁盘空间
- 备份校验步骤与恢复演练建议
- RMAN兼容备份方案

## 适用场景
- 全量物理备份执行
- 增量备份执行
- 逻辑导出方案
- 备份策略制定与校验

## 禁用场景
- 不实际执行备份操作
- 不删除备份文件
- 不修改实例配置
- 仅生成方案与步骤

## 识别/检查规则
1. 归档模式检查：V$DATABASE ARCHIVE LOG状态
2. 磁盘空间检查：备份目录可用空间
3. 备份历史：V$BACKUPSET查询最近备份
4. 归档日志连续性：归档日志无Gap

## 操作模板

```sql
-- ========== 1. 前置检查 ==========
-- 检查归档模式
SELECT NAME, LOG_MODE, OPEN_MODE, DATABASE_ROLE
  FROM V$DATABASE;

-- 检查归档状态
SELECT ARCHIVED, STATUS, NAME, COMPLETION_TIME
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 7
 ORDER BY COMPLETION_TIME DESC;

-- 检查最近备份
SELECT BACKUP_ID, BACKUP_TYPE, STATUS, START_TIME, END_TIME,
       BACKUP_PATH
  FROM V$BACKUPSET
 ORDER BY START_TIME DESC;

-- 检查磁盘空间（需在OS层面执行）
-- df -h /dm_backup

-- ========== 2. 物理备份方案 ==========
-- 全量备份（联机）
-- BACKUP DATABASE FULL TO "/dm_backup/full_&date" BACKUPSET "/dm_backup/full_&date";
-- 增量备份
-- BACKUP DATABASE INCREMENT TO "/dm_backup/incr_&date" BACKUPSET "/dm_backup/incr_&date";
-- 归档日志备份
-- BACKUP ARCHIVE LOG TO "/dm_backup/arch_&date" BACKUPSET "/dm_backup/arch_&date";

-- ========== 3. 逻辑导出方案 ==========
-- 全库逻辑导出
-- dexp USERID=SYSDBA/&password@&host:5236 FILE=full_&date.dmp LOG=full_&date.log DIRECTORY=/dm_backup FULL=Y
-- 按Schema导出
-- dexp USERID=SYSDBA/&password@&host:5236 SCHEMAS=&schema FILE=schema_&date.dmp LOG=schema_&date.log DIRECTORY=/dm_backup

-- ========== 4. 备份校验 ==========
-- 校验备份集
SELECT BACKUP_ID, BACKUP_TYPE, STATUS, BACKUP_PATH, START_TIME, END_TIME
  FROM V$BACKUPSET
 WHERE START_TIME > TO_DATE('&backup_date','YYYY-MM-DD')
 ORDER BY START_TIME;

-- 校验归档连续性
SELECT MIN(COMPLETION_TIME) AS MIN_ARCH_TIME,
       MAX(COMPLETION_TIME) AS MAX_ARCH_TIME,
       COUNT(*) AS ARCH_COUNT
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 1;
```

## 输出格式
- 前置检查报告：归档模式、空间、最近备份
- 备份方案：物理备份命令/逻辑导出命令
- 校验结果：备份集状态、归档连续性
- 恢复建议：恢复步骤概要

## 异常处理
- 归档未开启 -> 建议先开启归档模式再执行备份
- 磁盘空间不足 -> 清理过期备份或扩容
- 备份集状态异常 -> 重新执行备份
- 逻辑导出权限不足 -> 使用SYSDBA或具备EXP_FULL_DATABASE角色
