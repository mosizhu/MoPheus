---


name: "db-dm-instance-info-query"
description: "达梦实例基础信息与配置只读查询技能。核心能力：查询达梦版本、编译选项、字符集、关键参数配置、数据库与表空间列表、运行状态、License信息。适用场景：日常运维查询实例基础信息、版本确认、参数检查。禁用场景：不执行实例启停、不执行版本升级操作。"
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
# 达梦 实例基础信息查询

查询达梦数据库实例的基础信息，包括版本、字符集、运行状态、关键参数和表空间列表等，为运维巡检和问题排查提供基础数据。

## 核心能力
- 查询实例名称、状态、启动时间和序列号
- 查询数据库版本、编译信息和兼容模式
- 查询字符集、国家字符集和时区配置
- 查询关键运行参数（内存、会话、缓存等）
- 查询表空间列表与基本信息
- 查询License信息与授权状态

## 适用场景
- 日常运维查询实例基础信息
- 版本确认与兼容模式检查
- 参数核对与基线对比
- 交付前检查
- 升级前信息收集

## 禁用场景
- 仅执行只读查询，不修改任何配置参数
- 不执行实例启停操作
- 不执行版本升级操作
- 不执行安全基线检查（移交password-check/permission-scan技能）
- 自包含、单一职责

## 查询实例基本信息

```sql
-- 查询实例名称、状态、启动时间
SELECT NAME AS INSTANCE_NAME,
       INSTANCE_NUMBER,
       STATUS,
       STARTUP_TIME,
       VERSION
  FROM V$INSTANCE;

-- 查询数据库信息
SELECT NAME AS DB_NAME,
       CREATED,
       LOG_MODE,
       OPEN_MODE,
       DATABASE_ROLE,
       PLATFORM_NAME
  FROM V$DATABASE;

-- 查询版本与编译信息
SELECT BANNER
  FROM V$VERSION;
```

## 查询字符集与时区

```sql
-- 查询字符集相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('CHARSET',
                     'UNICODE_FLAG',
                     'LENGTH_IN_CHAR',
                     'TIME_ZONE',
                     'OS_NAME',
                     'COMPATIBLE_MODE');
```

## 查询关键运行参数

```sql
-- 查询内存、会话、缓存等核心参数
SELECT PARA_NAME,
       PARA_VALUE,
       DEFAULT_VALUE,
       IS_DYNAMIC,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MEMORY_POOL',
                     'MEMORY_TARGET',
                     'BUFFER',
                     'MAX_BUFFER',
                     'MAX_SESSIONS',
                     'MAX_SESSION_STATEMENT',
                     'WORK_THREAD_THREADS',
                     'IO_THR_GROUPS',
                     'FAST_COMMIT',
                     'REDO_BUF_SIZE',
                     'UNDO_RETENTION',
                     'SORT_BUF_SIZE',
                     'HJ_BUF_SIZE',
                     'DICT_BUF_SIZE')
 ORDER BY PARA_NAME;
```

## 查询表空间列表

```sql
-- 查询所有表空间信息
SELECT TABLESPACE_NAME,
       STATUS,
       CONTENTS,
       LOGGING,
       EXTENT_MANAGEMENT,
       ALLOCATION_TYPE,
       SEGMENT_SPACE_MANAGEMENT
  FROM DBA_TABLESPACES
 ORDER BY TABLESPACE_NAME;

-- 查询数据文件信息
SELECT TABLESPACE_NAME,
       FILE_NAME,
       FILE_ID,
       BYTES/1024/1024 AS SIZE_MB,
       AUTOEXTENSIBLE,
       MAXBYTES/1024/1024 AS MAX_SIZE_MB,
       INCREMENT_BY
  FROM DBA_DATA_FILES
 ORDER BY TABLESPACE_NAME, FILE_ID;
```

## 查询License信息

```sql
-- 查询License信息
SELECT ID           AS LICENSE_ID,
       SERIES_NO   AS LICENSE_SERIES,
       ISSUED_DATE,
       EXPIRED_DATE,
       AUTHORIZED_CUSTOMER,
       AUTHORIZED_PRODUCT,
       CPU_TYPE,
       CPU_NUM,
       MAX_SESSIONS,
       NOACTIVATING_FLAG
  FROM V$LICENSE;
```

## 查询运行状态指标

```sql
-- 查询实例运行状态统计
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME IN ('physical reads',
                'physical writes',
                'logical reads',
                'redo entries',
                'data blocks changed',
                'user commits',
                'user rollbacks',
                'execute count')
 ORDER BY NAME;
```

## 运维检查清单

1. 确认实例状态为 OPEN
2. 确认版本与预期一致
3. 确认字符集与业务需求匹配
4. 确认关键参数（MEMORY_POOL/BUFFER/MAX_SESSIONS）在合理范围
5. 确认所有表空间状态为 ONLINE
6. 确认License未过期
