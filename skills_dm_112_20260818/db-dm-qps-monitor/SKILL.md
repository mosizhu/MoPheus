---


name: "db-dm-qps-monitor"
description: "达梦实时性能指标监控与告警查询技能。核心能力：实时QPS/TPS统计、连接数与会话数监控、Buffer缓存命中率、物理读写统计、SQL执行统计、告警阈值配置查询。适用场景：性能指标实时监控、资源使用率检查、告警规则查询、故障应急指标采集。禁用场景：不修改告警阈值。"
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
# 达梦 实时性能指标监控

实时采集达梦数据库的QPS/TPS、连接数、Buffer缓存命中率、物理读写和SQL执行统计等运行指标，为性能监控和故障排查提供数据支撑。

## 核心能力
- 实时采集QPS/TPS统计
- 连接数与会话数监控
- Buffer缓存命中率查询
- 物理读写与内存使用统计
- SQL执行统计与排序内存分析
- 告警阈值配置查询

## 适用场景
- 性能指标实时监控
- 资源使用率检查
- 告警规则查询
- 故障应急指标采集
- 性能基线对比

## 禁用场景
- 不修改任何配置参数
- 不终止（KILL）会话
- 不触发告警
- 自包含、单一职责

## 查询QPS/TPS

```sql
-- 查询系统统计信息（QPS/TPS相关）
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME IN ('user commits',
                'user rollbacks',
                'execute count',
                'transaction count',
                'physical reads',
                'physical writes',
                'logical reads',
                'redo entries',
                'data blocks changed')
 ORDER BY NAME;

-- 计算QPS（执行次数/运行时间）
SELECT (SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'execute count') AS TOTAL_EXEC,
       (SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'user commits') AS TOTAL_COMMITS,
       (SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'user rollbacks') AS TOTAL_ROLLBACKS,
       (SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'transaction count') AS TOTAL_TRX,
       (SELECT TIMESTAMPDIFF(SECOND, STARTUP_TIME, SYSDATE) FROM V$INSTANCE) AS UPTIME_SECONDS,
       ROUND((SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'execute count') /
             NULLIF((SELECT TIMESTAMPDIFF(SECOND, STARTUP_TIME, SYSDATE) FROM V$INSTANCE), 0), 2) AS QPS,
       ROUND((SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'user commits') /
             NULLIF((SELECT TIMESTAMPDIFF(SECOND, STARTUP_TIME, SYSDATE) FROM V$INSTANCE), 0), 2) AS TPS;
```

## 查询连接数与会话数

```sql
-- 查询会话数统计
SELECT COUNT(*) AS TOTAL_SESSIONS,
       SUM(CASE WHEN STATE = 'ACTIVE' THEN 1 ELSE 0 END) AS ACTIVE_SESSIONS,
       SUM(CASE WHEN STATE = 'IDLE' THEN 1 ELSE 0 END) AS IDLE_SESSIONS,
       SUM(CASE WHEN STATE = 'WAITING' THEN 1 ELSE 0 END) AS WAITING_SESSIONS,
       (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MAX_SESSIONS') AS MAX_SESSIONS,
       ROUND(COUNT(*) * 100.0 /
         (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MAX_SESSIONS'), 2) AS SESSION_USAGE_PCT
  FROM V$SESSIONS;

-- 查询活跃会话的SQL执行
SELECT SESS_ID,
       SQL_TEXT,
       STATE,
       USER_NAME,
       CLNT_IP,
       CREATE_TIME
  FROM V$SESSIONS
 WHERE STATE = 'ACTIVE'
 ORDER BY CREATE_TIME ASC;
```

## 查询Buffer缓存命中率

```sql
-- 查询Buffer缓存命中率
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME IN ('physical reads',
                'physical reads cache',
                'physical reads direct',
                'physical writes',
                'logical reads',
                'data blocks changed',
                'free buffer requested',
                'free buffer scanned',
                'cache hits',
                'cache miss')
 ORDER BY NAME;

-- 计算缓存命中率
SELECT ROUND(
       (SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'cache hits') * 100.0 /
       NULLIF((SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'cache hits') +
              (SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'cache miss'), 0), 2
       ) AS CACHE_HIT_RATIO_PCT,
       (SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'cache hits') AS CACHE_HITS,
       (SELECT VALUE FROM V$SYSSTAT WHERE NAME = 'cache miss') AS CACHE_MISS;

-- 查询Buffer Pool配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('BUFFER',
                     'MAX_BUFFER',
                     'RECYCLE',
                     'FAST_POOL_PAGES',
                     'KEEP',
                     'SORT_BUF_SIZE',
                     'HJ_BUF_SIZE',
                     'DICT_BUF_SIZE')
 ORDER BY PARA_NAME;
```

## 查询物理读写统计

```sql
-- 查询物理读写统计
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME IN ('physical reads',
                'physical writes',
                'physical reads direct',
                'physical writes direct',
                'redo entries',
                'redo size',
                'physical reads cache')
 ORDER BY NAME;

-- 查询检查点与LSN信息
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME IN ('checkpoint count',
                'checkpoint LSN',
                'redo log space requests',
                'redo log space wait time')
 ORDER BY NAME;
```

## 查询SQL执行统计

```sql
-- 查询SQL执行内存统计
SELECT NAME,
       VALUE,
       DESCRIPTION
  FROM V$SYSSTAT
 WHERE NAME IN ('sorts (memory)',
                'sorts (disk)',
                'sorts (rows)',
                'hash joins',
                'merge joins',
                'nested loop joins',
                'table scans (long tables)',
                'table scans (short tables)',
                'execute count',
                'parse count')
 ORDER BY NAME;

-- 查询TOP SQL内存使用
SELECT SQL_TEXT,
       EXEC_NUM AS EXECUTIONS,
       EXEC_TIME AS ELAPSED_MS,
       N_LOGIC_READS AS LOGICAL_READS,
       N_PHY_READS AS PHYSICAL_READS,
       MEM_USED AS MEMORY_BYTES
  FROM V$SQLSTAT
 ORDER BY MEM_USED DESC
 LIMIT 10;
```

## 查询内存使用情况

```sql
-- 查询内存池使用情况
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MEMORY_POOL',
                     'MEMORY_TARGET',
                     'MEMORY_N_POOL',
                     'MAX_OS_MEMORY',
                     'BUFFER',
                     'MAX_BUFFER')
 ORDER BY PARA_NAME;

-- 查询内存使用率
SELECT MEMORY_POOL_SIZE,
       TOTAL_MEMORY,
       USED_MEMORY,
       ROUND(USED_MEMORY * 100.0 / NULLIF(TOTAL_MEMORY, 0), 2) AS MEMORY_USAGE_PCT
  FROM V$MEM_POOL_SUMMARY;
```

## 运维检查清单

1. 确认QPS/TPS在合理范围
2. 确认会话数使用率低于80%
3. 确认Buffer缓存命中率高于95%
4. 确认物理读写比率合理
5. 确认内存使用率低于80%
6. 确认无大量磁盘排序
