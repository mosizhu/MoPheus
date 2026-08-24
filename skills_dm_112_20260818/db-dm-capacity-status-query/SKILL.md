---


name: "db-dm-capacity-status-query"
description: "达梦容量与存储空间状态查询技能。核心能力：查询表空间使用率、数据文件大小、段大小、剩余空间、自增ID使用率预警。适用场景：查询空间使用情况、检测空间增长趋势、表膨胀预警。禁用场景：不执行数据删除、不执行表空间收缩。"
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
# 达梦 容量与存储空间状态查询

查询达梦数据库的表空间使用率、数据文件大小、段大小和剩余空间，为容量规划和空间预警提供数据支撑。

## 核心能力
- 查询表空间使用率与剩余空间
- 查询数据文件大小与自动扩展状态
- 查询段（表/索引）大小排名
- 查询表大小与记录数
- 检测表膨胀与空间增长趋势

## 适用场景
- 空间使用情况查询
- 空间增长趋势检测
- 表膨胀预警
- 容量规划与扩容评估
- 大表识别与优化

## 禁用场景
- 不执行数据删除
- 不执行表空间收缩（SHRINK）
- 不执行分区合并
- 不修改任何参数
- 自包含、单一职责

## 查询表空间使用率

```sql
-- 查询表空间总使用率
SELECT T.TABLESPACE_NAME,
       ROUND(SUM(F.BYTES)/1024/1024/1024, 2) AS TOTAL_GB,
       ROUND(SUM(F.BYTES)/1024/1024/1024, 2) -
       ROUND(NVL(SUM(FS.BYTES),0)/1024/1024/1024, 2) AS USED_GB,
       ROUND(NVL(SUM(FS.BYTES),0)/1024/1024/1024, 2) AS FREE_GB,
       ROUND((1 - NVL(SUM(FS.BYTES),0) / NULLIF(SUM(F.BYTES),0)) * 100, 2) AS USAGE_PCT
  FROM DBA_TABLESPACES T
  JOIN DBA_DATA_FILES F ON T.TABLESPACE_NAME = F.TABLESPACE_NAME
  LEFT JOIN DBA_FREE_SPACE FS ON F.TABLESPACE_NAME = FS.TABLESPACE_NAME
                              AND F.FILE_ID = FS.FILE_ID
 GROUP BY T.TABLESPACE_NAME
 ORDER BY USAGE_PCT DESC;

-- 查询表空间使用率超过80%的预警
SELECT T.TABLESPACE_NAME,
       ROUND(SUM(F.BYTES)/1024/1024/1024, 2) AS TOTAL_GB,
       ROUND(SUM(F.BYTES)/1024/1024/1024, 2) -
       ROUND(NVL(SUM(FS.BYTES),0)/1024/1024/1024, 2) AS USED_GB,
       ROUND(NVL(SUM(FS.BYTES),0)/1024/1024/1024, 2) AS FREE_GB,
       ROUND((1 - NVL(SUM(FS.BYTES),0) / NULLIF(SUM(F.BYTES),0)) * 100, 2) AS USAGE_PCT
  FROM DBA_TABLESPACES T
  JOIN DBA_DATA_FILES F ON T.TABLESPACE_NAME = F.TABLESPACE_NAME
  LEFT JOIN DBA_FREE_SPACE FS ON F.TABLESPACE_NAME = FS.TABLESPACE_NAME
                              AND F.FILE_ID = FS.FILE_ID
 GROUP BY T.TABLESPACE_NAME
HAVING ROUND((1 - NVL(SUM(FS.BYTES),0) / NULLIF(SUM(F.BYTES),0)) * 100, 2) > 80
 ORDER BY USAGE_PCT DESC;
```

## 查询数据文件信息

```sql
-- 查询数据文件大小与自动扩展状态
SELECT TABLESPACE_NAME,
       FILE_NAME,
       FILE_ID,
       ROUND(BYTES/1024/1024, 2) AS SIZE_MB,
       AUTOEXTENSIBLE,
       ROUND(MAXBYTES/1024/1024, 2) AS MAX_SIZE_MB,
       ROUND(INCREMENT_BY * 8 / 1024, 2) AS INCREMENT_MB,
       ROUND(USER_BYTES/1024/1024, 2) AS USER_SIZE_MB,
       ONLINE_STATUS
  FROM DBA_DATA_FILES
 ORDER BY TABLESPACE_NAME, FILE_ID;
```

## 查询段大小排名

```sql
-- 查询最大的20个段（表/索引）
SELECT OWNER,
       SEGMENT_NAME,
       SEGMENT_TYPE,
       TABLESPACE_NAME,
       ROUND(BYTES/1024/1024, 2) AS SIZE_MB,
       ROUND(BYTES/1024/1024/1024, 4) AS SIZE_GB,
       BLOCKS,
       EXTENTS
  FROM DBA_SEGMENTS
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
 ORDER BY BYTES DESC
 LIMIT 20;

-- 按表大小排名
SELECT OWNER,
       SEGMENT_NAME AS TABLE_NAME,
       TABLESPACE_NAME,
       ROUND(BYTES/1024/1024, 2) AS SIZE_MB,
       BLOCKS,
       EXTENTS
  FROM DBA_SEGMENTS
 WHERE SEGMENT_TYPE = 'TABLE'
   AND OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
 ORDER BY BYTES DESC
 LIMIT 20;

-- 按索引大小排名
SELECT OWNER,
       SEGMENT_NAME AS INDEX_NAME,
       TABLESPACE_NAME,
       ROUND(BYTES/1024/1024, 2) AS SIZE_MB,
       BLOCKS,
       EXTENTS
  FROM DBA_SEGMENTS
 WHERE SEGMENT_TYPE = 'INDEX'
   AND OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
 ORDER BY BYTES DESC
 LIMIT 20;
```

## 查询表记录数与大小

```sql
-- 查询表的记录数估算与大小
SELECT S.OWNER,
       S.SEGMENT_NAME AS TABLE_NAME,
       S.TABLESPACE_NAME,
       ROUND(S.BYTES/1024/1024, 2) AS SIZE_MB,
       S.BLOCKS,
       T.NUM_ROWS,
       T.LAST_ANALYZED
  FROM DBA_SEGMENTS S
  LEFT JOIN DBA_TABLES T ON S.OWNER = T.OWNER AND S.SEGMENT_NAME = T.TABLE_NAME
 WHERE S.SEGMENT_TYPE = 'TABLE'
   AND S.OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
 ORDER BY S.BYTES DESC
 LIMIT 30;
```

## 查询自增列使用率

```sql
-- 查询自增列信息
SELECT OWNER,
       TABLE_NAME,
       COLUMN_NAME,
       IDENTITY_COLUMN,
       SEQUENCE_NAME
  FROM DBA_TAB_IDENTITY_COLS
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
 ORDER BY OWNER, TABLE_NAME;

-- 查询序列使用情况
SELECT SEQUENCE_OWNER,
       SEQUENCE_NAME,
       MIN_VALUE,
       MAX_VALUE,
       INCREMENT_BY,
       LAST_NUMBER,
       ROUND(LAST_NUMBER / NULLIF(MAX_VALUE, 0) * 100, 4) AS USAGE_PCT
  FROM DBA_SEQUENCES
 WHERE SEQUENCE_OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
 ORDER BY USAGE_PCT DESC;
```

## 运维检查清单

1. 确认所有表空间使用率低于80%
2. 确认数据文件有合理的自动扩展空间
3. 确认无异常大的表（需优化或分区）
4. 确认序列使用率在安全范围
5. 确认表段大小与统计信息匹配
