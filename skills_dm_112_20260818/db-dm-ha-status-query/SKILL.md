---


name: "db-dm-ha-status-query"
description: "达梦数据守护集群状态查询技能。核心能力：查询V$DMWATCHER、V$DMMAL_INFO、V$INSTANCE（mode/status），获取主备角色、守护进程状态、MAL链路状态、同步模式、集群健康度。适用场景：高可用集群巡检、主备状态确认、MAL链路排查、故障排查前置。禁用场景：不执行故障转移、不修改集群配置。"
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
# 达梦 数据守护集群状态查询

查询达梦数据守护（Data Watch）集群状态，包括主备角色、守护进程状态、MAL链路状态、同步模式与集群健康度。

## 核心能力
- 查询V$DMWATCHER守护进程状态
- 查询V$DMMAL_INFO MAL链路状态
- 查询V$INSTANCE实例角色与状态
- 查询同步模式（SYNC/ASYNC/TIMELY）
- 集群健康度评估

## 适用场景
- 高可用集群巡检
- 主备状态确认
- MAL链路排查
- 故障排查前置信息收集

## 禁用场景
- 不执行故障转移操作
- 不修改集群配置
- 不启停守护进程
- 自包含、单一职责

## 查询实例角色与状态

```sql
-- 查询实例基本信息与角色
SELECT NAME AS INSTANCE_NAME,
       INSTANCE_NUMBER,
       STATUS,
       STARTUP_TIME,
       VERSION,
       DATABASE_ROLE
  FROM V$INSTANCE;

-- 查询数据库模式与角色
SELECT NAME AS DB_NAME,
       OPEN_MODE,
       DATABASE_ROLE,
       PROTECTION_MODE,
       PROTECTION_LEVEL,
       LOG_MODE,
       FORCE_LOGGING
  FROM V$DATABASE;

-- 角色说明:
-- PRIMARY:   主库
-- STANDBY:   备库
-- NORMAL:    普通模式（非数据守护）
-- 角色对照:
-- STATUS: OPEN/MOUNT/SUSPEND
-- DATABASE_ROLE: PRIMARY/STANDBY
```

## 查询守护进程状态

```sql
-- 查询守护进程信息
SELECT *
  FROM V$DMWATCHER;

-- 守护进程关键字段:
-- DW_NAME:       守护进程名
-- DW_TYPE:       守护类型(GLOBAL/LOCAL)
-- DW_SUB_TYPE:   守护子类型
-- DW_MODE:       守护模式(AUTO/MANUAL)
-- DW_STATUS:     守护状态(OPEN/CLOSING/STARTING)
-- DW_CTL_TIMEOUT: 控制超时
-- INST_OGUID:    OGUID
-- INST_GROUP:    实例组

-- 查询守护进程配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('DW_MODE',
                     'DW_ERROR_WAIT',
                     'DW_INACTIVE_INTERVAL',
                     'DW_MAX_SVR_MODE')
 ORDER BY PARA_NAME;
```

## 查询MAL链路状态

```sql
-- 查询MAL链路信息
SELECT *
  FROM V$DMMAL_INFO;

-- MAL关键字段:
-- MAL_NAME:       MAL名称
-- MAL_INST_NAME:  实例名
-- MAL_HOST:       MAL通信IP
-- MAL_PORT:       MAL通信端口
-- MAL_DW_PORT:    MAL守护端口
-- MAL_INST_HOST:  实例IP
-- MAL_INST_PORT:  实例端口

-- 查询MAL配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MAL_INI',
                     'MAL_CONN_INTERVAL',
                     'MAL_CHECK_INTERVAL',
                     'MAL_COMBIN',
                     'MAL_VOTE_HOST',
                     'MAL_VOTE_PORT')
 ORDER BY PARA_NAME;
```

## 查询同步模式与延迟

```sql
-- 查询数据守护同步配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('DW_MODE',
                     'ARCH_INI',
                     'RLOG_SEND_BUF',
                     'RLOG_RECV_BUF',
                     'RLOG_POOL_SIZE')
 ORDER BY PARA_NAME;

-- 查询归档配置
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_TIMER_NAME
  FROM V$ARCHIVE_DEST
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');

-- 同步模式说明:
-- SYNC:    同步发送，主库等待备库确认后才提交
-- ASYNC:   异步发送，主库不等待备库确认
-- TIMELY:  实时归档，主库实时发送日志到备库
-- UNSYNC:  未同步（异常状态）
```

## 查询RLOG与LSN状态

```sql
-- 查询Redo日志信息
SELECT *
  FROM V$RLOG;

-- RLOG关键字段:
-- LSN:              当前LSN
-- N_LSN:            新LSN
-- FREE_SPACE:       空闲空间
-- TOTAL_SPACE:      总空间
-- CUR_LSN:          当前LSN
-- NEXT_LSN:         下一LSN
-- FILE_LSN:         文件LSN
-- FLUSH_LSN:        刷新LSN
-- CLSN:             Checkpoint LSN

-- 查询归档日志状态
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN
  FROM V$ARCHIVED_LOG
 ORDER BY ARCH_NAME;
```

## 集群健康度检查

```sql
-- 查询集群实例状态汇总
SELECT NAME AS INSTANCE_NAME,
       STATUS,
       DATABASE_ROLE
  FROM V$INSTANCE
 UNION ALL
SELECT DW_NAME, DW_STATUS, DW_MODE
  FROM V$DMWATCHER;

-- 查询OGID配置
SELECT PARA_NAME,
       PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'OGUID';

-- 检查是否存在脑裂风险（多个PRIMARY）
SELECT NAME,
       DATABASE_ROLE,
       STATUS
  FROM V$INSTANCE
 WHERE DATABASE_ROLE = 'PRIMARY';
```

## 集群巡检检查清单

1. 确认主库DATABASE_ROLE=PRIMARY且STATUS=OPEN
2. 确认备库DATABASE_ROLE=STANDBY且STATUS=OPEN
3. 确认守护进程DW_STATUS=OPEN
4. 确认MAL链路正常（V$DMMAL_INFO有记录）
5. 确认同步模式符合预期（SYNC/ASYNC/TIMELY）
6. 确认归档状态正常（ARCH_STATUS=ACTIVE）
7. 确认OGID一致
8. 确认无脑裂风险（仅一个PRIMARY）
