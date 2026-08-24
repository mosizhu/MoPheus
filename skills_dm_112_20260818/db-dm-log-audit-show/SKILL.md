---


name: "db-dm-log-audit-show"
description: "达梦日志与审计查看技能。核心能力：查询告警日志位置、审计配置、V$AUDITRECORDS审计记录、日志配置查询、慢查询日志统计分析。适用场景：错误日志排查、审计日志查看、等保合规审计、日志配置检查。禁用场景：不修改日志配置、不清理日志文件。"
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
# 达梦 日志与审计查看

查询达梦数据库的告警日志位置、审计配置、审计记录和日志配置，为错误排查、安全审计和合规检查提供数据支撑。

## 核心能力
- 查询告警日志文件位置与配置
- 查询审计功能配置与开关状态
- 查询审计记录（V$AUDITRECORDS）
- 查询慢查询日志配置与统计
- 查询日志轮转配置

## 适用场景
- 错误日志排查
- 审计日志查看与合规检查
- 等保合规审计
- 慢查询日志分析
- 日志配置检查

## 禁用场景
- 不修改日志配置
- 不清理日志文件
- 不修改审计开关
- 自包含、单一职责

## 查询告警日志配置

```sql
-- 查询日志相关参数配置
SELECT PARA_NAME,
       PARA_VALUE,
       DEFAULT_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('SVR_LOG',
                     'SQL_TRACE_MASK',
                     'SQL_LOG_MASK',
                     'TRACE_EXPRESS',
                     'LOG_BUFFER_SIZE',
                     'RLOG_SEND_THRESHOLD',
                     'RLOG_RECV_THRESHOLD',
                     'COMPATIBLE_MODE')
 ORDER BY PARA_NAME;

-- 查询实例运行路径与日志位置
SELECT NAME AS INSTANCE_NAME,
       INSTANCE_NUMBER,
       STATUS,
       STARTUP_TIME,
       VERSION
  FROM V$INSTANCE;

-- 查询数据库创建信息
SELECT NAME AS DB_NAME,
       CREATED,
       LOG_MODE
  FROM V$DATABASE;
```

## 查询审计配置

```sql
-- 查询审计相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ENABLE_AUDIT',
                     'AUDIT_FILE_FULL',
                     'AUDIT_OUTPUT_TYPE',
                     'AUDIT_FILE_PATH',
                     'AUDIT_MAX_FILE_SIZE',
                     'AUDIT_MAX_FILE_COUNT')
 ORDER BY PARA_NAME;

-- 查询审计级别
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME LIKE '%AUDIT%';
```

## 查询审计记录

```sql
-- 查询审计记录（近期）
SELECT TIMESTAMP,
       USER_ID,
       USER_NAME,
       ACTION_NAME,
       OBJECT_TYPE,
       OBJECT_NAME,
       SQL_TEXT,
       RETURNCODE,
       SESSION_ID,
       CLIENT_IP
  FROM V$AUDITRECORDS
 ORDER BY TIMESTAMP DESC
 LIMIT 50;

-- 按操作类型统计审计记录
SELECT ACTION_NAME,
       OBJECT_TYPE,
       COUNT(*) AS RECORD_COUNT,
       MAX(TIMESTAMP) AS LAST_ACTION_TIME
  FROM V$AUDITRECORDS
 GROUP BY ACTION_NAME, OBJECT_TYPE
 ORDER BY RECORD_COUNT DESC;

-- 按用户统计审计记录
SELECT USER_NAME,
       ACTION_NAME,
       COUNT(*) AS RECORD_COUNT,
       MAX(TIMESTAMP) AS LAST_ACTION_TIME
  FROM V$AUDITRECORDS
 GROUP BY USER_NAME, ACTION_NAME
 ORDER BY RECORD_COUNT DESC;

-- 查询登录失败审计记录
SELECT TIMESTAMP,
       USER_NAME,
       CLIENT_IP,
       SESSION_ID,
       RETURNCODE,
       SQL_TEXT
  FROM V$AUDITRECORDS
 WHERE ACTION_NAME = 'LOGON'
   AND RETURNCODE != 0
 ORDER BY TIMESTAMP DESC
 LIMIT 20;
```

## 查询慢查询日志配置

```sql
-- 查询慢查询日志相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('SQL_LOG_MASK',
                     'SQL_TRACE_MASK',
                     'ENABLE_MONITOR',
                     'MONITOR_SQL_TIME',
                     'MONITOR_INTERVAL',
                     'ENABLE_MONITOR_DMSQL')
 ORDER BY PARA_NAME;
```

## 查询慢SQL统计

```sql
-- 查询慢SQL统计（基于V$SQLSTAT）
SELECT SQL_TEXT,
       SQL_ID,
       EXEC_NUM AS EXECUTIONS,
       EXEC_TIME AS TOTAL_MS,
       ROUND(EXEC_TIME / NULLIF(EXEC_NUM, 0), 2) AS AVG_MS,
       N_LOGIC_READS AS LOGICAL_READS,
       N_PHY_READS AS PHYSICAL_READS,
       LAST_EXEC_TIME
  FROM V$SQLSTAT
 WHERE EXEC_TIME / NULLIF(EXEC_NUM, 0) > 1000
 ORDER BY AVG_MS DESC
 LIMIT 20;

-- 慢SQL统计汇总
SELECT COUNT(*) AS SLOW_SQL_COUNT,
       ROUND(AVG(EXEC_TIME / NULLIF(EXEC_NUM, 0)), 2) AS AVG_MS,
       ROUND(MAX(EXEC_TIME / NULLIF(EXEC_NUM, 0)), 2) AS MAX_MS,
       SUM(EXEC_NUM) AS TOTAL_EXECUTIONS
  FROM V$SQLSTAT
 WHERE EXEC_TIME / NULLIF(EXEC_NUM, 0) > 1000;
```

## 查询日志轮转配置

```sql
-- 查询日志文件路径与大小配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('SVR_LOG',
                     'LOG_BUFFER_SIZE',
                     'TRACE_EXPRESS')
 ORDER BY PARA_NAME;

-- 查询系统运行状态与运行时长
SELECT NAME,
       INSTANCE_NUMBER,
       STATUS,
       STARTUP_TIME,
       TIMESTAMPDIFF(HOUR, STARTUP_TIME, SYSDATE) AS UPTIME_HOURS
  FROM V$INSTANCE;
```

## 运维检查清单

1. 确认审计功能已开启（等保要求）
2. 确认审计文件路径有效且有足够空间
3. 确认慢查询日志阈值合理
4. 确认无大量登录失败记录
5. 确认日志配置符合规范
