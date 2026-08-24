---


name: "db-dm-rto-rpo-assess"
description: "达梦RTO/RPO评估技能。核心能力：评估RTO（检测+切换+验证）和RPO（同步模式+归档频率），分析同步模式（SYNC/ASYNC/TIMELY）与SLA差距。适用场景：容灾架构评估、SLA达标验证、同步模式选型、容灾演练后评估。禁用场景：不执行切换、不修改架构、不实际演练。"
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
# 达梦 RTO/RPO 评估

量化评估达梦数据守护架构的RTO（恢复时间目标）与RPO（恢复点目标），分析SLA差距。

## 核心能力
- 评估RTO（故障检测+切换+验证时间）
- 评估RPO（同步模式+归档频率决定）
- 分析同步模式（SYNC/ASYNC/TIMELY）
- SLA差距分析与优化建议

## 适用场景
- 容灾架构评估
- SLA达标验证
- 同步模式选型
- 容灾演练后评估
- 灾备建设验收

## 禁用场景
- 不执行切换操作
- 不修改架构
- 不实际演练
- 仅做量化评估与SLA校验
- 自包含、单一职责

## 查询同步模式与RPO评估

```sql
-- 查询数据守护同步模式
SELECT PARA_VALUE AS DW_MODE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'DW_MODE';

-- 查询归档配置
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');

-- 查询归档目标
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN
  FROM V$ARCHIVE_DEST
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');

-- RPO评估:
-- SYNC模式:   RPO=0（同步发送，主库等待备库确认）
-- ASYNC模式:  RPO>0（异步发送，可能丢失未同步日志）
-- TIMELY模式: RPO≈0（实时归档，延迟极小）

-- 查询当前LSN差距（RPO指标）
SELECT ARCH_DEST AS STANDBY,
       ARCH_TYPE AS SYNC_MODE,
       ARCH_STATUS,
       (SELECT CUR_LSN FROM V$RLOG) AS PRIMARY_LSN,
       ARCH_FLUSH_LSN AS STANDBY_LSN,
       (SELECT CUR_LSN FROM V$RLOG) - ARCH_FLUSH_LSN AS LSN_GAP
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');
```

## 查询故障检测参数与RTO评估

```sql
-- 查询守护进程参数（影响RTO检测时间）
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('DW_MODE',
                     'DW_ERROR_WAIT',
                     'DW_INACTIVE_INTERVAL',
                     'DW_MAX_SVR_MODE',
                     'MAL_CHECK_INTERVAL',
                     'MAL_CONN_INTERVAL',
                     'OGUID')
 ORDER BY PARA_NAME;

-- RTO评估:
-- RTO = 检测时间 + 切换时间 + 验证时间
-- 检测时间 ≈ DW_ERROR_WAIT + MAL_CHECK_INTERVAL
-- 切换时间 ≈ 5-30秒（取决于备库apply速度）
-- 验证时间 ≈ 30-120秒（取决于应用验证复杂度）

-- 查询守护进程状态
SELECT DW_NAME,
       DW_STATUS,
       DW_MODE
  FROM V$DMWATCHER;
```

## 查询集群拓扑与角色

```sql
-- 查询实例角色
SELECT NAME AS INSTANCE_NAME,
       STATUS,
       DATABASE_ROLE,
       STARTUP_TIME
  FROM V$INSTANCE;

-- 查询MAL拓扑
SELECT MAL_NAME,
       MAL_INST_NAME,
       MAL_HOST,
       MAL_PORT,
       MAL_DW_PORT
  FROM V$DMMAL_INFO;

-- 查询数据库角色与保护模式
SELECT NAME AS DB_NAME,
       OPEN_MODE,
       DATABASE_ROLE,
       PROTECTION_MODE,
       PROTECTION_LEVEL
  FROM V$DATABASE;

-- 查询实例数量
SELECT COUNT(*) AS INSTANCE_COUNT
  FROM V$INSTANCE;
```

## 评估归档频率与RPO

```sql
-- 查询归档参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ARCH_INI',
                     'ARCH_FLUSH_BUF',
                     'ARCH_TASK_QNUM',
                     'RLOG_SEND_BUF',
                     'RLOG_RECV_BUF',
                     'RLOG_POOL_SIZE')
 ORDER BY PARA_NAME;

-- 查询RLOG状态
SELECT CUR_LSN,
       FILE_LSN,
       FLUSH_LSN,
       CLSN AS CKPT_LSN,
       FREE_SPACE,
       TOTAL_SPACE
  FROM V$RLOG;

-- 查询归档刷新LSN与主库LSN差距
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_FLUSH_LSN,
       (SELECT CUR_LSN FROM V$RLOG) AS PRIMARY_LSN,
       (SELECT CUR_LSN FROM V$RLOG) - ARCH_FLUSH_LSN AS RPO_LSN_GAP
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');
```

## SLA差距分析

```sql
-- 综合RTO/RPO评估
SELECT
  (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'DW_MODE') AS SYNC_MODE,
  (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'DW_ERROR_WAIT') AS DETECT_TIMEOUT,
  (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MAL_CHECK_INTERVAL') AS MAL_CHECK_INTERVAL,
  (SELECT CUR_LSN FROM V$RLOG) AS PRIMARY_LSN,
  (SELECT ARCH_FLUSH_LSN FROM V$ARCHIVED_LOG
    WHERE ARCH_TYPE IN ('TIMELY','SYNC') FETCH FIRST 1 ROWS ONLY) AS STANDBY_LSN,
  CASE
    WHEN (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'DW_MODE') = 'SYNC'
    THEN 'RPO=0（同步模式）'
    WHEN (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'DW_MODE') = 'TIMELY'
    THEN 'RPO≈0（实时归档）'
    ELSE 'RPO>0（异步模式，存在数据丢失风险）'
  END AS RPO_ASSESSMENT;

-- 查询备库apply进度
SELECT ARCH_NAME,
       ARCH_STATUS,
       ARCH_SAME_LSN AS RECV_LSN,
       ARCH_FLUSH_LSN AS APPLY_LSN,
       ARCH_SAME_LSN - ARCH_FLUSH_LSN AS APPLY_GAP
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');
```

## RTO/RPO评估检查清单

1. 确认同步模式符合RPO要求（SYNC: RPO=0, ASYNC: RPO>0）
2. 确认DW_ERROR_WAIT设置合理（影响检测时间）
3. 确认MAL_CHECK_INTERVAL设置合理（影响检测频率）
4. 评估RTO = 检测时间+切换时间+验证时间
5. 评估RPO = 同步模式决定（SYNC=0, ASYNC>0）
6. 确认SLA差距是否可接受
7. 如RPO不达标，建议升级为SYNC或TIMELY模式
8. 如RTO不达标，建议优化检测参数与切换流程
