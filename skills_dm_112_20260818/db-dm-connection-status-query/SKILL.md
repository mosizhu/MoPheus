---


name: "db-dm-connection-status-query"
description: "达梦连接与会话状态查询技能。核心能力：查询连接数使用率、会话状态分布、空闲会话列表、长事务会话、会话来源统计、等待事件分析。适用场景：连接数监控、会话状态分析、连接来源排查、空闲事务检测。禁用场景：不修改连接参数、不执行KILL会话操作。"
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
# 达梦 连接与会话状态查询

查询达梦数据库的连接数使用情况、会话状态分布、空闲会话、长事务会话及连接来源统计，为连接管理和性能排查提供数据支撑。

## 核心能力
- 查询当前连接数与最大连接数使用率
- 查询会话状态分布（ACTIVE/IDLE/WAITING）
- 查询空闲会话列表及持续时间
- 查询长事务会话及其SQL
- 查询会话来源IP与客户端统计
- 查询会话等待事件

## 适用场景
- 连接数监控与容量评估
- 会话状态分析与异常排查
- 连接来源审计与异常IP定位
- 空闲事务检测与清理建议
- 长事务排查与告警

## 禁用场景
- 仅执行只读查询，不修改任何连接参数
- 不执行KILL会话操作
- 不修改连接池配置
- 自包含、单一职责

## 查询连接数使用率

```sql
-- 查询当前会话数与最大会话数
SELECT COUNT(*) AS CURRENT_SESSIONS,
       (SELECT PARA_VALUE
          FROM V$PARAMETER
         WHERE PARA_NAME = 'MAX_SESSIONS') AS MAX_SESSIONS,
       ROUND(COUNT(*) * 100.0 /
         (SELECT PARA_VALUE
            FROM V$PARAMETER
           WHERE PARA_NAME = 'MAX_SESSIONS'), 2) AS USAGE_PCT
  FROM V$SESSIONS
 WHERE STATE IS NOT NULL;

-- 按状态分组统计会话数
SELECT STATE,
       COUNT(*) AS SESSION_COUNT
  FROM V$SESSIONS
 GROUP BY STATE
 ORDER BY SESSION_COUNT DESC;
```

## 查询空闲会话

```sql
-- 查询空闲会话及其持续时间
SELECT SESS_ID,
       SQL_TEXT,
       STATE,
       CREATE_TIME,
       CLNT_IP,
       CLNT_HOST,
       USER_NAME,
       CURR_SCHEMA,
       SESSIONTIMEOUT
  FROM V$SESSIONS
 WHERE STATE = 'IDLE'
 ORDER BY CREATE_TIME ASC;

-- 查询长时间空闲会话（超过30分钟）
SELECT SESS_ID,
       SQL_TEXT,
       STATE,
       CREATE_TIME,
       CLNT_IP,
       USER_NAME,
       TIMESTAMPDIFF(MINUTE, CREATE_TIME, SYSDATE) AS IDLE_MINUTES
  FROM V$SESSIONS
 WHERE STATE = 'IDLE'
   AND TIMESTAMPDIFF(MINUTE, CREATE_TIME, SYSDATE) > 30
 ORDER BY IDLE_MINUTES DESC;
```

## 查询长事务会话

```sql
-- 查询活跃事务会话及其SQL
SELECT SESS_ID,
       SQL_TEXT,
       STATE,
       TRX_ID,
       CREATE_TIME,
       CLNT_IP,
       USER_NAME,
       CURR_SCHEMA,
       TIMESTAMPDIFF(SECOND, CREATE_TIME, SYSDATE) AS DURATION_SECONDS
  FROM V$SESSIONS
 WHERE STATE = 'ACTIVE'
   AND TRX_ID IS NOT NULL
 ORDER BY DURATION_SECONDS DESC;

-- 查询事务持续时间和状态
SELECT TRX_ID,
       SESS_ID,
       STATUS,
       START_TIME,
       TIMESTAMPDIFF(SECOND, START_TIME, SYSDATE) AS TRX_DURATION_SECONDS
  FROM V$TRX
 ORDER BY TRX_DURATION_SECONDS DESC;
```

## 查询会话来源统计

```sql
-- 按来源IP统计会话数
SELECT CLNT_IP,
       COUNT(*) AS SESSION_COUNT,
       MAX(CREATE_TIME) AS LAST_CONNECT
  FROM V$SESSIONS
 WHERE CLNT_IP IS NOT NULL
 GROUP BY CLNT_IP
 ORDER BY SESSION_COUNT DESC;

-- 按用户名统计会话数
SELECT USER_NAME,
       COUNT(*) AS SESSION_COUNT,
       COUNT(DISTINCT CLNT_IP) AS IP_COUNT
  FROM V$SESSIONS
 WHERE USER_NAME IS NOT NULL
 GROUP BY USER_NAME
 ORDER BY SESSION_COUNT DESC;

-- 按客户端主机统计会话数
SELECT CLNT_HOST,
       CLNT_IP,
       COUNT(*) AS SESSION_COUNT
  FROM V$SESSIONS
 WHERE CLNT_HOST IS NOT NULL
 GROUP BY CLNT_HOST, CLNT_IP
 ORDER BY SESSION_COUNT DESC;
```

## 查询会话等待事件

```sql
-- 查询当前会话等待事件
SELECT SESS_ID,
       SQL_TEXT,
       STATE,
       WAIT_DESC,
       CLNT_IP,
       USER_NAME
  FROM V$SESSIONS
 WHERE STATE = 'WAITING'
 ORDER BY SESS_ID;

-- 查询会话详情（含线程信息）
SELECT S.SESS_ID,
       S.SQL_TEXT,
       S.STATE,
       S.CREATE_TIME,
       S.CLNT_IP,
       S.CLNT_HOST,
       S.USER_NAME,
       S.CURR_SCHEMA,
       S.APPLICATION,
       P.THREAD_ID,
       P.THREAD_DESC
  FROM V$SESSIONS S
  LEFT JOIN V$PROCESS P ON S.SESS_ID = P.SESS_ID
 WHERE S.STATE IS NOT NULL
 ORDER BY S.CREATE_TIME DESC;
```

## 运维检查清单

1. 确认连接数使用率低于80%
2. 确认无长时间空闲会话（>30分钟）
3. 确认无异常来源IP连接
4. 确认长事务持续时间在合理范围
5. 确认无大量等待会话堆积
