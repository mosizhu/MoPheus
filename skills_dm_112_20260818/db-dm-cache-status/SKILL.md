---
name: "db-dm-cache-status"
description: "达梦 Buffer 缓冲池缓存状态只读巡检技能。核心能力：通过 V$BUFFERPOOL、V$SYSSTAT、V$BUFFER_LRU_LAST 等视图查看 KEEP/RECYCLE/NORMAL 缓冲池命中率、脏页、读命中、空闲页与内存池使用，输出缓存健康度。适用场景：缓存命中率巡检、内存不足/抖动排查、KEEP/RECYCLE 池配置评估、性能问题前的缓存层诊断。禁用场景：不修改缓冲池参数、不执行实例启停、不调整 BUFFER/MAX_BUFFER、不采集业务数据。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 5236
    desc: "达梦实例端口"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 Buffer 缓冲池缓存状态

只读采集达梦 Buffer 缓冲池运行状态，计算命中率、脏页、读命中与空闲页，结合内存池视图输出缓存健康度，为缓存抖动/内存不足排查提供数据支撑。本技能为只读（query）。

## 核心能力
- 查看各缓冲池（NORMAL/KEEP/RECYCLE）命中率与读命中
- 统计脏页（LRU_LAST 链）与空闲页
- 结合 V$SYSSTAT 计算全局逻辑读命中率
- 关联 V$MEM_POOL 观察内存池压力
- 输出缓存健康度结论

## 适用场景
- 缓冲池命中率例行巡检
- 内存不足/缓存抖动导致的性能劣化排查
- KEEP/RECYCLE 池使用评估
- 性能问题前的缓存层诊断

## 禁用场景
- 仅执行只读查询，不修改任何参数
- 不调整 BUFFER / MAX_BUFFER
- 不执行实例启停
- 不采集业务表数据

## 各缓冲池命中率与读命中

```sql
SELECT NAME,
       BUF_SIZE,
       FREE,
       BUF_SIZE - FREE                       AS USED_BUFFERS,
       HIT                                   AS HIT_COUNT,
       N_READ                                AS PHYSICAL_READS,
       N_WRITE                               AS PHYSICAL_WRITES,
       CASE WHEN (HIT + N_READ) > 0
            THEN ROUND(HIT * 100.0 / (HIT + N_READ), 4)
            ELSE 0 END                       AS HIT_RATIO_PCT
  FROM V$BUFFERPOOL
 ORDER BY NAME;
```

## 全局逻辑读命中率（V$SYSSTAT）

```sql
SELECT ROUND(
         (1 - SUM(CASE WHEN NAME='physical reads' THEN VALUE ELSE 0 END)
              * 1.0
              / NULLIF(SUM(CASE WHEN NAME IN ('logical reads','db block gets') THEN VALUE ELSE 0 END),0)
         ) * 100, 4) AS GLOBAL_BUF_HIT_RATIO_PCT
  FROM V$SYSSTAT
 WHERE NAME IN ('physical reads','logical reads','db block gets');
```

## 脏页与空闲页（LRU 链）

```sql
-- LRU_LAST 近似代表脏页链长度（待刷盘的脏缓冲）
SELECT COUNT(*) AS DIRTY_PAGE_ESTIMATE
  FROM V$BUFFER_LRU_LAST;

-- 各缓冲池空闲比例概览
SELECT NAME,
       BUF_SIZE,
       FREE,
       ROUND(FREE * 100.0 / NULLIF(BUF_SIZE,0), 2) AS FREE_PCT
  FROM V$BUFFERPOOL
 ORDER BY NAME;
```

## 内存池压力（V$MEM_POOL）

```sql
SELECT POOL,
       SUM(TOTAL_SIZE)/1024/1024 AS TOTAL_MB,
       SUM(N_FREE)/1024/1024     AS FREE_MB,
       SUM(TOTAL_SIZE - N_FREE)/1024/1024 AS USED_MB
  FROM V$MEM_POOL
 GROUP BY POOL
 ORDER BY USED_MB DESC;
```

## 只读声明
本技能所有语句均为 SELECT 只读查询，不产生任何写操作，对实例无副作用。

## 异常处理
- 若 V$BUFFERPOOL 统计为 0：提示实例可能处于 MOUNT/RESTRICT，缓冲统计不可用。
- 若命中率显著偏低（如 <90%）：提示可能存在 BUFFER 不足或大量全表扫描，建议结合 db-dm-perf-deepdive 进一步分析（本技能不改参数）。
- 连接异常：提示检查 instance_host:instance_port 与凭据，不输出内部错误。
- 不返回数据库原始错误堆栈。

## 输出模板
```json
{
  "skill": "db-dm-cache-status",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "read_only": true,
  "buffer_pools": [
    {"name": "NORMAL", "buf_size": 125000, "free": 3000, "hit_ratio_pct": 99.21, "dirty_est": 1200},
    {"name": "KEEP",   "buf_size": 0,      "free": 0,    "hit_ratio_pct": 0,    "dirty_est": 0},
    {"name": "RECYCLE","buf_size": 0,      "free": 0,    "hit_ratio_pct": 0,    "dirty_est": 0}
  ],
  "global_buf_hit_ratio_pct": 99.18,
  "health": "正常（命中率>99%）"
}
```
