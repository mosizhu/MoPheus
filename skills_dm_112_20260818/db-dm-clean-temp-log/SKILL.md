---


name: "db-dm-clean-temp-log"
description: "达梦临时文件与日志安全清理技能。核心能力：查询临时段占用、追踪文件、告警日志、安全清理过期追踪文件、VACUUM日志管理。适用场景：磁盘空间不足时的日志清理、临时文件整理、过期日志归档前清理。禁用场景：不清理当前正在写入的活跃日志、不清理WAL/Redo日志、不删除数据文件。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦数据库实例地址（host:port）"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦 临时文件与日志清理

安全清理达梦数据库的临时段、追踪文件和过期日志文件，在磁盘空间不足时提供清理方案，遵循先评估再清理后验证的原则。

## 核心能力
- 查询临时段与临时表空间使用情况
- 查询追踪文件与告警日志占用
- 评估可清理的临时文件
- 安全清理过期追踪文件
- VACUUM与日志管理

## 适用场景
- 磁盘空间不足时的日志清理
- 临时文件整理
- 过期日志归档前清理
- 临时表空间空间回收

## 禁用场景
- 不清理当前正在写入的活跃日志
- 不清理WAL/Redo日志
- 不删除数据文件
- 不删除业务表数据
- 清理前必须确认备份
- 所有清理遵循「先评估、再清理、后验证」

## 查询临时段与临时表空间

```sql
-- 查询临时表空间使用情况
SELECT T.TABLESPACE_NAME,
       ROUND(SUM(F.BYTES)/1024/1024, 2) AS TOTAL_MB,
       ROUND(NVL(SUM(FS.BYTES),0)/1024/1024, 2) AS FREE_MB,
       ROUND((SUM(F.BYTES) - NVL(SUM(FS.BYTES),0))/1024/1024, 2) AS USED_MB,
       ROUND((1 - NVL(SUM(FS.BYTES),0) / NULLIF(SUM(F.BYTES),0)) * 100, 2) AS USAGE_PCT
  FROM DBA_TABLESPACES T
  JOIN DBA_DATA_FILES F ON T.TABLESPACE_NAME = F.TABLESPACE_NAME
  LEFT JOIN DBA_FREE_SPACE FS ON F.TABLESPACE_NAME = FS.TABLESPACE_NAME
 WHERE T.CONTENTS = 'TEMPORARY'
 GROUP BY T.TABLESPACE_NAME;

-- 查询临时段信息
SELECT OWNER,
       SEGMENT_NAME,
       TABLESPACE_NAME,
       ROUND(BYTES/1024/1024, 2) AS SIZE_MB,
       BLOCKS,
       EXTENTS
  FROM DBA_SEGMENTS
 WHERE SEGMENT_TYPE LIKE 'TEMPORARY%'
    OR TABLESPACE_NAME LIKE '%TEMP%'
 ORDER BY BYTES DESC;
```

## 查询临时表与会话临时段

```sql
-- 查询使用临时段的会话
SELECT S.SESS_ID,
       S.SQL_TEXT,
       S.USER_NAME,
       S.CLNT_IP,
       S.STATE,
       S.CREATE_TIME
  FROM V$SESSIONS S
 WHERE S.SQL_TEXT LIKE '%TEMP%'
    OR S.SQL_TEXT LIKE '%SORT%'
    OR S.SQL_TEXT LIKE '%HASH%'
 ORDER BY S.CREATE_TIME ASC;

-- 查询排序内存使用统计
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME IN ('sorts (memory)',
                'sorts (disk)',
                'sorts (rows)',
                'workarea memory allocated',
                'workarea executions - optimal',
                'workarea executions - onepass',
                'workarea executions - multipass')
 ORDER BY NAME;
```

## 临时表空间空间回收

```sql
-- 步骤1: 评估临时表空间可回收空间
SELECT TABLESPACE_NAME,
       ROUND(SUM(BYTES)/1024/1024, 2) AS TOTAL_MB,
       ROUND(NVL(SUM(FREE_SPACE),0)/1024/1024, 2) AS FREE_MB
  FROM DBA_TEMP_FILES
 GROUP BY TABLESPACE_NAME;

-- 步骤2: 收缩临时表空间（仅在无活跃临时段时执行）
-- 注意：确认无活跃会话使用临时段后再执行
-- ALTER TABLESPACE TEMP SHRINK SPACE;

-- 步骤3: 验证临时表空间收缩效果
SELECT TABLESPACE_NAME,
       ROUND(SUM(BYTES)/1024/1024, 2) AS TOTAL_MB
  FROM DBA_TEMP_FILES
 GROUP BY TABLESPACE_NAME;
```

## 查询追踪文件与告警日志

```sql
-- 查询日志与追踪文件路径
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('SVR_LOG',
                     'TRACE_EXPRESS',
                     'LOG_BUFFER_SIZE');

-- 查询审计日志文件配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('AUDIT_FILE_PATH',
                     'AUDIT_MAX_FILE_SIZE',
                     'AUDIT_MAX_FILE_COUNT',
                     'ENABLE_AUDIT');

-- 查询告警日志大小（通过OS查询）
-- 以下SQL输出日志路径供DBA在OS层面检查文件大小
SELECT '日志路径参数查询结果' AS NOTE;

SELECT PARA_NAME,
       PARA_VALUE AS FILE_PATH
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('SVR_LOG');
```

## 安全清理过期追踪文件

```sql
-- 步骤1: 查询DM安装路径（用于定位trace文件目录）
SELECT ID,
       NAME,
       SVR_VERSION
  FROM V$INSTANCE;

-- 步骤2: 禁用过期追踪文件（通过系统过程）
-- 注意：以下操作需DBA在OS层面执行文件清理
-- 清理策略：
-- 1. 保留最近7天的trace文件
-- 2. 保留最近30天的审计日志
-- 3. 不清理当前正在写入的文件
-- 4. 不清理redo/WAL日志

-- 步骤3: 清理后的验证查询
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME IN ('physical reads',
                'physical writes',
                'redo entries',
                'user commits')
 ORDER BY NAME;
```

## VACUUM与统计信息管理

```sql
-- 查询需要VACUUM的表（统计信息过期）
SELECT OWNER,
       TABLE_NAME,
       LAST_ANALYZED,
       NUM_ROWS,
       BLOCKS
  FROM DBA_TABLES
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
   AND (LAST_ANALYZED IS NULL
        OR LAST_ANALYZED < SYSDATE - 7)
 ORDER BY OWNER, TABLE_NAME;

-- 评估清理效果（查询段大小变化）
SELECT OWNER,
       SEGMENT_NAME,
       SEGMENT_TYPE,
       TABLESPACE_NAME,
       ROUND(BYTES/1024/1024, 2) AS SIZE_MB,
       BLOCKS,
       EXTENTS
  FROM DBA_SEGMENTS
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
   AND SEGMENT_TYPE = 'TABLE'
 ORDER BY BYTES DESC
 LIMIT 20;
```

## 清理检查清单

1. 确认备份完整后再清理
2. 确认无活跃会话使用临时段
3. 确认不清理活跃Redo/WAL日志
4. 确认不清理当前写入的追踪文件
5. 清理后验证空间回收效果
6. 记录清理操作日志
