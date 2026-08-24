---


name: "db-dm-perf-deepdive"
description: "达梦性能深度分析技能（只读）。核心能力：V$SYSTEM_EVENT等待事件统计、V$SQLSTATS TOP SQL分析、Buffer命中率深度分析、V$SYSSTAT系统统计、锁竞争与争用分析、会话级性能采样。适用场景：性能瓶颈定位、等待事件分析、TOP SQL优化。禁用场景：不修改任何参数、不创建索引、不终止会话，仅只读采集与分析。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 性能深度分析

从等待事件、TOP SQL、Buffer缓存、系统统计、锁竞争多维度深度分析实例性能。

## 核心能力
- V$SYSTEM_EVENT等待事件统计与TOP排名
- V$SQLSTATS TOP SQL分析（按耗时/逻辑读/执行次数）
- Buffer命中率与缓存效率深度分析
- V$SYSSTAT系统级统计指标采集
- 锁竞争与争用分析
- 会话级性能采样与会话等待事件

## 适用场景
- 性能瓶颈定位
- 等待事件根因分析
- TOP SQL优化前置分析
- 缓存效率评估
- 锁竞争诊断

## 禁用场景
- 不修改任何配置参数
- 不创建/删除索引
- 不终止会话
- 仅只读采集与分析

## 阈值评估表

| 指标 | 正常 | 警告 | 严重 |
|------|------|------|------|
| Buffer命中率 | >95% | 90-95% | <90% |
| 等待事件TOP1占比 | <20% | 20-40% | >40% |
| 慢SQL平均耗时(ms) | <100 | 100-500 | >500 |
| 活跃锁等待数 | 0 | 1-5 | >5 |
| 排序内存使用率 | <70% | 70-85% | >85% |

## 操作模板

```sql
-- ========== 1. 等待事件分析 ==========
-- TOP 20 系统级等待事件
SELECT EVENT, TOTAL_WAITS, TIME_WAITED,
       ROUND(TIME_WAITED/DECODE(TOTAL_WAITS,0,1,TOTAL_WAITS),2) AS AVG_WAIT_MS,
       ROUND(TIME_WAITED*100/SUM(TIME_WAITED) OVER(),2) AS PCT
  FROM V$SYSTEM_EVENT
 WHERE EVENT NOT LIKE '%SQL*Net%'
 ORDER BY TIME_WAITED DESC;

-- 活跃会话等待事件
SELECT SID, EVENT, WAIT_TIME, SECONDS_IN_WAIT, STATE
  FROM V$SESSION_WAIT
 WHERE EVENT NOT LIKE '%SQL*Net%'
   AND STATE = 'WAITING'
 ORDER BY SECONDS_IN_WAIT DESC;

-- ========== 2. TOP SQL分析 ==========
-- 按耗时排序 TOP 20
SELECT SQL_ID, SQL_TEXT, EXECUTIONS,
       ELAPSED_TIME/DECODE(EXECUTIONS,0,1,EXECUTIONS) AS AVG_ELAPSED_MS,
       BUFFER_GETS, DISK_READS,
       ROUND(BUFFER_GETS/DECODE(EXECUTIONS,0,1,EXECUTIONS),2) AS AVG_BUFFER_GETS
  FROM V$SQLSTATS
 ORDER BY ELAPSED_TIME DESC;

-- 按逻辑读排序 TOP 20
SELECT SQL_ID, SQL_TEXT, EXECUTIONS, BUFFER_GETS,
       ROUND(BUFFER_GETS/DECODE(EXECUTIONS,0,1,EXECUTIONS),2) AS AVG_BUFFER_GETS,
       DISK_READS
  FROM V$SQLSTATS
 ORDER BY BUFFER_GETS DESC;

-- 按执行次数排序 TOP 20
SELECT SQL_ID, SQL_TEXT, EXECUTIONS,
       ELAPSED_TIME/DECODE(EXECUTIONS,0,1,EXECUTIONS) AS AVG_ELAPSED_MS
  FROM V$SQLSTATS
 ORDER BY EXECUTIONS DESC;

-- ========== 3. Buffer命中率分析 ==========
-- Buffer Pool命中率
SELECT NAME, VALUE
  FROM V$SYSSTAT
 WHERE NAME IN ('physical_reads','physical_writes',
                'consistent_gets','db_block_gets');

-- 计算命中率
-- Buffer命中率 = 1 - (physical_reads / (consistent_gets + db_block_gets)) * 100

-- Buffer Pool详细状态
SELECT NAME, BLOCK_SIZE, TOTAL_SIZE, FREE_SIZE,
       ROUND((1-FREE_SIZE/TOTAL_SIZE)*100,2) AS USED_PCT
  FROM V$BUFFERPOOL;

-- ========== 4. 系统统计指标 ==========
-- 关键系统统计
SELECT STAT_NAME, STAT_VAL
  FROM V$SYSSTAT
 WHERE STAT_NAME IN ('user_commits','user_rollbacks',
                     'redo_entries','redo_size',
                     'physical_reads','physical_writes',
                     'sorts_memory','sorts_disk',
                     'parse_count','hard_parse_count');

-- 排序统计
SELECT STAT_NAME, STAT_VAL
  FROM V$SYSSTAT
 WHERE STAT_NAME LIKE 'sorts%';

-- 解析统计
SELECT STAT_NAME, STAT_VAL
  FROM V$SYSSTAT
 WHERE STAT_NAME LIKE 'parse%';

-- ========== 5. 锁竞争分析 ==========
-- 行锁等待
SELECT * FROM V$LOCK WHERE BLOCKED = 1;

-- 锁等待统计
SELECT TRUNCID, TABLE_ID, LOCK_TYPE, BLOCKED, BLOCKER
  FROM V$LOCK
 WHERE BLOCKED = 1 OR BLOCKER = 1;

-- ========== 6. 会话级采样 ==========
-- 活跃会话概览
SELECT SID, SERIAL#, USERNAME, STATUS, SCHEMANAME,
       OSUSER, MACHINE, PROGRAM, EVENT, WAIT_TIME,
       SQL_ID, LOGON_TIME
  FROM V$SESSIONS
 WHERE STATUS = 'ACTIVE';

-- 长时间运行会话
SELECT SID, SERIAL#, USERNAME, STATUS, LAST_CALL_ET,
       EVENT, SQL_ID
  FROM V$SESSIONS
 WHERE STATUS = 'ACTIVE' AND LAST_CALL_ET > 60
 ORDER BY LAST_CALL_ET DESC;
```

## 分析报告输出

输出结构化性能分析报告：
1. **等待事件TOP分析**：识别主要瓶颈
2. **TOP SQL清单**：按多维度排序的SQL列表
3. **Buffer命中率评估**：缓存效率与优化方向
4. **锁竞争分析**：活跃锁等待与争用根因
5. **优化建议**：针对性优化方向
