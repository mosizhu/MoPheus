---


name: "db-dm-restore-test-check"
description: "达梦恢复可行性检查技能。核心能力：备份文件完整性校验、归档日志连续性检查、PITR时间点恢复可行性评估，涵盖恢复序列（全量+增量+归档）、数据一致性验证。适用场景：备份可恢复性验证、恢复方案评估、灾备演练前检查、归档链完整性确认。禁用场景：不执行实际恢复操作、不修改备份文件、不删除备份数据。"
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
# 达梦 恢复可行性检查

检查达梦数据库备份可恢复性，评估备份文件完整性、归档日志连续性与PITR时间点恢复可行性。

## 核心能力
- 备份文件完整性校验
- 归档日志连续性检查
- PITR时间点恢复可行性评估
- 恢复序列评估（全量+增量+归档）
- 数据一致性验证方案

## 适用场景
- 备份可恢复性验证
- 恢复方案评估
- 灾备演练前检查
- 归档链完整性确认

## 禁用场景
- 不执行实际恢复操作
- 不修改备份文件
- 不删除备份数据
- 不清理归档日志
- 自包含、单一职责

## 检查备份集完整性

```sql
-- 查询所有备份集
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

-- 检查最近全量备份
SELECT BACKUPSET_NAME,
       BACKUPSET_PATH,
       BACKUP_DATE,
       BACKUP_LSN
  FROM V$BACKUPSET
 WHERE BACKUP_TYPE = 0
   AND BACKUP_DATE = (SELECT MAX(BACKUP_DATE)
                        FROM V$BACKUPSET
                       WHERE BACKUP_TYPE = 0);

-- 检查增量备份覆盖范围
SELECT BACKUPSET_NAME,
       BACKUPSET_PATH,
       BACKUP_DATE,
       BACKUP_LSN,
       LAG(BACKUP_LSN) OVER (ORDER BY BACKUP_DATE) AS PREV_LSN
  FROM V$BACKUPSET
 WHERE BACKUP_TYPE IN (0, 1)
 ORDER BY BACKUP_DATE;
```

## 检查归档日志连续性

```sql
-- 查询归档日志状态
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN
  FROM V$ARCHIVED_LOG
 ORDER BY ARCH_NAME;

-- 检查归档模式
SELECT NAME AS DB_NAME,
       LOG_MODE
  FROM V$DATABASE;
-- LOG_MODE: ARCHIVELOG=归档模式（可PITR）

-- 检查RLOG与LSN状态
SELECT CUR_LSN,
       FILE_LSN,
       FLUSH_LSN,
       CLSN AS CKPT_LSN
  FROM V$RLOG;

-- 检查备份LSN与当前LSN差距
SELECT (SELECT BACKUP_LSN
          FROM V$BACKUPSET
         WHERE BACKUP_TYPE = 0
         ORDER BY BACKUP_DATE DESC FETCH FIRST 1 ROWS ONLY) AS LAST_FULL_LSN,
       (SELECT CUR_LSN FROM V$RLOG) AS CURRENT_LSN,
       (SELECT CUR_LSN FROM V$RLOG) -
       (SELECT BACKUP_LSN
          FROM V$BACKUPSET
         WHERE BACKUP_TYPE = 0
         ORDER BY BACKUP_DATE DESC FETCH FIRST 1 ROWS ONLY) AS LSN_GAP;
```

## PITR恢复可行性评估

```sql
-- 查询归档日志路径配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ARCH_INI',
                     'BAK_PATH',
                     'BAK_RESERVE_TIME')
 ORDER BY PARA_NAME;

-- 检查归档目标
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS
  FROM V$ARCHIVE_DEST
 ORDER BY ARCH_NAME;

-- PITR恢复序列:
-- 1. 全量备份恢复: dmrman restore database '/dm.ini' from backupset '/backup/full_xxx';
-- 2. 增量备份恢复: dmrman recover database '/dm.ini' with backupset '/backup/incr_xxx';
-- 3. 归档日志恢复: dmrman recover database '/dm.ini' with archivedir '/dmdata/arch';
-- 4. 指定时间点恢复: dmrman recover database '/dm.ini' until '2026-08-14 10:00:00';

-- 评估PITR可行性条件:
-- 1. 存在全量备份且备份完整
-- 2. 归档模式为ARCHIVELOG
-- 3. 归档日志从全量备份LSN到目标时间点连续无缺口
-- 4. 归档目录中日志文件存在且可用
```

## 检查恢复配置

```sql
-- 查询恢复相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('BAK_PATH',
                     'BAK_USE_AP',
                     'BAK_RESERVE_TIME',
                     'ARCH_INI',
                     'RLOG_POOL_SIZE',
                     'REDO_BUF_SIZE')
 ORDER BY PARA_NAME;

-- 检查实例角色（恢复前确认）
SELECT NAME AS INSTANCE_NAME,
       STATUS,
       DATABASE_ROLE
  FROM V$INSTANCE;

-- 检查数据库模式
SELECT NAME AS DB_NAME,
       OPEN_MODE,
       DATABASE_ROLE,
       LOG_MODE
  FROM V$DATABASE;
```

## 数据一致性验证方案

```sql
-- 恢复后关键表行数验证
SELECT TABLE_NAME,
       NUM_ROWS,
       LAST_ANALYZED
  FROM DBA_TABLES
 WHERE OWNER = UPPER('&schema_name')
   AND TABLE_NAME IN ('&key_table1', '&key_table2')
 ORDER BY TABLE_NAME;

-- 恢复后LSN一致性验证
SELECT CUR_LSN,
       FILE_LSN,
       FLUSH_LSN,
       CLSN AS CKPT_LSN
  FROM V$RLOG;

-- 恢复后数据库状态验证
SELECT NAME AS DB_NAME,
       OPEN_MODE,
       DATABASE_ROLE,
       LOG_MODE,
       CREATED
  FROM V$DATABASE;

-- 恢复后实例状态验证
SELECT NAME,
       STATUS,
       STARTUP_TIME
  FROM V$INSTANCE;
```

## 恢复可行性检查清单

1. 确认存在有效的全量备份
2. 确认归档模式为ARCHIVELOG
3. 确认归档日志从备份LSN到当前连续无缺口
4. 确认增量备份覆盖全量备份到当前之间的LSN
5. 确认备份文件路径可访问
6. 确认恢复序列正确（全量->增量->归档->时间点）
7. 确认目标恢复时间点在归档日志覆盖范围内
8. 恢复后验证关键表数据一致
9. 恢复后验证LSN与数据库状态正常
