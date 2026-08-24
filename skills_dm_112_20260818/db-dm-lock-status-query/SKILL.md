---


name: "db-dm-lock-status-query"
description: "达梦锁与事务状态查询技能。核心能力：查询行锁等待、表锁、死锁检测、事务状态、锁超时配置、等待事件分析。适用场景：锁等待排查、死锁分析、事务状态监控、并发问题诊断。禁用场景：不修改隔离级别、不执行KILL事务或会话。"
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
# 达梦 锁与事务状态查询

查询达梦数据库的锁等待、表锁、死锁日志、事务状态和锁超时配置，为并发问题诊断和死锁分析提供数据支撑。

## 核心能力
- 查询行锁等待链与阻塞关系
- 查询表级锁信息
- 查询死锁日志与回滚信息
- 查询事务状态与锁持有情况
- 查询锁超时配置参数

## 适用场景
- 锁等待排查与阻塞源定位
- 死锁分析与根因追溯
- 事务状态监控
- 并发问题诊断
- 长事务与锁超时排查

## 禁用场景
- 仅执行只读查询，不修改隔离级别
- 不执行KILL事务或会话操作
- 不修改锁超时参数
- 自包含、单一职责

## 查询锁等待与阻塞链

```sql
-- 查询事务等待关系（谁阻塞谁）
SELECT WAIT_TRX_ID AS WAITING_TRX,
       WAIT_TRX_ID AS BLOCKED_TRX,
       WAIT_TIME,
       WAIT_FROM_TRX AS BLOCKING_TRX
  FROM V$TRXWAIT
 ORDER BY WAIT_TIME DESC;

-- 查询被阻塞会话的详细信息
SELECT W.WAIT_TRX_ID AS WAITING_TRX_ID,
       W.WAIT_TIME,
       S.SESS_ID AS WAITING_SESS_ID,
       S.SQL_TEXT AS WAITING_SQL,
       S.USER_NAME AS WAITING_USER,
       S.CLNT_IP AS WAITING_IP,
       W.WAIT_FROM_TRX AS BLOCKING_TRX_ID
  FROM V$TRXWAIT W
  LEFT JOIN V$SESSIONS S ON W.WAIT_TRX_ID = S.TRX_ID
 ORDER BY W.WAIT_TIME DESC;

-- 查询等待锁的完整阻塞链
SELECT S1.SESS_ID AS BLOCKED_SESS_ID,
       S1.SQL_TEXT AS BLOCKED_SQL,
       S1.USER_NAME AS BLOCKED_USER,
       S2.SESS_ID AS BLOCKING_SESS_ID,
       S2.SQL_TEXT AS BLOCKING_SQL,
       S2.USER_NAME AS BLOCKING_USER,
       W.WAIT_TIME
  FROM V$TRXWAIT W
  LEFT JOIN V$SESSIONS S1 ON W.WAIT_TRX_ID = S1.TRX_ID
  LEFT JOIN V$SESSIONS S2 ON W.WAIT_FROM_TRX_ID = S2.TRX_ID
 ORDER BY W.WAIT_TIME DESC;
```

## 查询表级锁

```sql
-- 查询当前持有的锁
SELECT TRX_ID,
       TID,
       TABLE_ID,
       LMODE,
       BLOCKED,
       LTYPE,
       LADDR
  FROM V$LOCK
 WHERE LTYPE = 'OBJECT'
 ORDER BY TRX_ID;

-- 查询对象锁的表名
SELECT L.TRX_ID,
       L.TABLE_ID,
       L.LMODE,
       L.BLOCKED,
       O.NAME AS TABLE_NAME,
       O.SCHID
  FROM V$LOCK L
  LEFT JOIN SYS.SYSOBJECTS O ON L.TABLE_ID = O.ID
 WHERE L.LTYPE = 'OBJECT'
 ORDER BY L.TRX_ID;
```

## 查询事务状态

```sql
-- 查询所有活跃事务
SELECT TRX_ID,
       SESS_ID,
       STATUS,
       ISOLATION_LEVEL,
       START_TIME,
       READ_ONLY,
       TIMESTAMPDIFF(SECOND, START_TIME, SYSDATE) AS DURATION_SECONDS
  FROM V$TRX
 WHERE STATUS = 'ACTIVE'
 ORDER BY DURATION_SECONDS DESC;

-- 查询事务持有锁的详细信息
SELECT T.TRX_ID,
       T.SESS_ID,
       T.STATUS,
       T.START_TIME,
       S.SQL_TEXT,
       S.USER_NAME,
       S.CLNT_IP
  FROM V$TRX T
  LEFT JOIN V$SESSIONS S ON T.TRX_ID = S.TRX_ID
 WHERE T.STATUS = 'ACTIVE'
 ORDER BY T.START_TIME ASC;
```

## 查询锁超时配置

```sql
-- 查询锁超时相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DEFAULT_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('TRX_TIMEOUT',
                     'LOCK_TID_MODE',
                     'ISOLATION_LEVEL',
                     'ENABLE_MONITOR',
                     'COMPATIBLE_MODE')
 ORDER BY PARA_NAME;
```

## 查询行锁等待

```sql
-- 查询行级锁等待
SELECT L.TRX_ID,
       L.TABLE_ID,
       L.ROW_IDX,
       L.LMODE,
       L.BLOCKED,
       O.NAME AS TABLE_NAME,
       S.SQL_TEXT,
       S.USER_NAME,
       S.SESS_ID
  FROM V$LOCK L
  LEFT JOIN SYS.SYSOBJECTS O ON L.TABLE_ID = O.ID
  LEFT JOIN V$SESSIONS S ON L.TRX_ID = S.TRX_ID
 WHERE L.LTYPE = 'TID'
   AND L.BLOCKED = 1
 ORDER BY L.TRX_ID;
```

## 查询死锁日志

```sql
-- 查询死锁相关的告警日志（通过系统视图）
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME LIKE '%deadlock%'
    OR NAME LIKE '%dead_lock%'
    OR NAME LIKE '%lock%';

-- 查询事务回滚统计
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME IN ('user rollbacks',
                'deadlocks',
                'transaction aborts',
                'lock waits',
                'row lock waits',
                'lock wait time')
 ORDER BY NAME;
```

## 运维检查清单

1. 确认无长时间锁等待（>5秒）
2. 确认无死锁发生
3. 确认事务持续时间在合理范围
4. 确认锁超时参数配置合理
5. 确认无大量行锁阻塞
