---


name: "db-dm-replica-delay-check"
description: "达梦主备同步延迟专项检查技能。核心能力：查询V$RLOG、V$DMMAL_INFO、归档日志状态，分析LSN差距、同步延迟、归档状态、备库应用进度。适用场景：复制延迟排查、延迟根因定位、LSN一致性检查、主备同步诊断。禁用场景：不执行主从切换、不修改复制参数。"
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
# 达梦 主备同步延迟专项检查

检查达梦数据守护主备同步延迟，分析LSN差距、归档状态与备库应用进度。

## 核心能力
- 查询V$RLOG LSN信息
- 查询V$DMMAL_INFO MAL链路状态
- 分析LSN差距（主备差距）
- 查询归档状态与备库应用进度
- 延迟根因定位

## 适用场景
- 复制延迟排查
- 延迟根因定位
- LSN一致性检查
- 主备同步诊断
- 切换前一致性确认

## 禁用场景
- 不执行主从切换
- 不修改复制参数
- 不修改归档配置
- 自包含、单一职责

## 查询RLOG与LSN信息

```sql
-- 查询RLOG信息（主库执行）
SELECT CUR_LSN,
       NEXT_LSN,
       FILE_LSN,
       FLUSH_LSN,
       CLSN AS CKPT_LSN,
       FREE_SPACE,
       TOTAL_SPACE
  FROM V$RLOG;

-- LSN说明:
-- CUR_LSN:    当前LSN（最新写入位置）
-- FILE_LSN:   文件LSN（已写入Redo文件的LSN）
-- FLUSH_LSN:  刷新LSN（已刷盘的LSN）
-- CLSN:       Checkpoint LSN（检查点LSN）
-- 主备延迟 = 主库CUR_LSN - 备库CUR_LSN

-- 查询备库RLOG信息（备库执行）
SELECT CUR_LSN,
       NEXT_LSN,
       FILE_LSN,
       FLUSH_LSN,
       CLSN AS CKPT_LSN
  FROM V$RLOG;
```

## 查询MAL链路与同步状态

```sql
-- 查询MAL链路信息
SELECT MAL_NAME,
       MAL_INST_NAME,
       MAL_HOST,
       MAL_PORT,
       MAL_DW_PORT,
       MAL_INST_HOST,
       MAL_INST_PORT
  FROM V$DMMAL_INFO;

-- 查询归档链路状态
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC')
 ORDER BY ARCH_NAME;

-- ARCH_STATUS说明:
-- ACTIVE:   归档活跃（正常）
-- STOPPED:  归档停止（异常）
-- INVALID:  归档无效
-- ARCH_SAME_LSN:  归档同步LSN（备库已接收的LSN）
-- ARCH_FLUSH_LSN: 归档刷新LSN（备库已应用的LSN）
```

## 计算主备延迟

```sql
-- 主库执行：查询主库当前LSN
SELECT 'PRIMARY' AS ROLE,
       CUR_LSN AS PRIMARY_CUR_LSN,
       FILE_LSN AS PRIMARY_FILE_LSN,
       FLUSH_LSN AS PRIMARY_FLUSH_LSN
  FROM V$RLOG;

-- 主库执行：查询归档同步LSN（代表备库接收进度）
SELECT ARCH_DEST AS STANDBY_NAME,
       ARCH_TYPE AS SYNC_MODE,
       ARCH_STATUS,
       ARCH_SAME_LSN AS STANDBY_RECV_LSN,
       ARCH_FLUSH_LSN AS STANDBY_APPLY_LSN,
       (SELECT CUR_LSN FROM V$RLOG) AS PRIMARY_CUR_LSN,
       (SELECT CUR_LSN FROM V$RLOG) - ARCH_FLUSH_LSN AS LSN_GAP
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');

-- 备库执行：查询备库当前LSN
SELECT 'STANDBY' AS ROLE,
       CUR_LSN AS STANDBY_CUR_LSN,
       FILE_LSN AS STANDBY_FILE_LSN,
       FLUSH_LSN AS STANDBY_FLUSH_LSN
  FROM V$RLOG;
```

## 查询归档配置与延迟分析

```sql
-- 查询归档目标配置
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_TIMER_NAME
  FROM V$ARCHIVE_DEST
 ORDER BY ARCH_NAME;

-- 查询归档相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ARCH_INI',
                     'RLOG_SEND_BUF',
                     'RLOG_RECV_BUF',
                     'RLOG_POOL_SIZE',
                     'DW_MODE',
                     'DW_ERROR_WAIT')
 ORDER BY PARA_NAME;

-- 查询同步模式
SELECT PARA_VALUE AS DW_MODE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'DW_MODE';
-- DW_MODE说明:
-- SYNC:  同步模式（延迟最小，但主库性能受备库影响）
-- ASYNC: 异步模式（延迟较大，主库性能不受影响）
```

## 查询备库应用状态

```sql
-- 备库执行：查询实例角色与状态
SELECT NAME AS INSTANCE_NAME,
       STATUS,
       DATABASE_ROLE
  FROM V$INSTANCE;

-- 备库执行：查询Redo应用状态
SELECT CUR_LSN,
       FILE_LSN,
       FLUSH_LSN,
       CLSN AS CKPT_LSN
  FROM V$RLOG;

-- 查询备库是否在正常接收日志
SELECT ARCH_NAME,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');

-- 查询守护进程状态（备库）
SELECT DW_NAME,
       DW_STATUS,
       DW_MODE
  FROM V$DMWATCHER;
```

## 延迟排查检查清单

1. 查询主库CUR_LSN与备库CUR_LSN差距
2. 确认归档状态ARCH_STATUS=ACTIVE
3. 确认MAL链路V$DMMAL_INFO正常
4. 确认同步模式（SYNC延迟最小，ASYNC延迟较大）
5. 检查备库STATUS=OPEN且DATABASE_ROLE=STANDBY
6. 确认归档LSN持续增长（非停滞）
7. 检查网络带宽与MAL通信延迟
8. 如延迟持续增长，评估是否需要重建备库
