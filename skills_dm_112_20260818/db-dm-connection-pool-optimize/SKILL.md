---


name: "db-dm-connection-pool-optimize"
description: "达梦连接池优化分析技能（只读）。核心能力：连接数使用率分析、空闲连接检测、连接保活策略评估、会话资源消耗分析、连接池参数推荐。适用场景：连接池配置优化、空闲连接清理、连接泄漏排查。禁用场景：不修改连接参数、不终止连接，仅产出分析与建议。"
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
# 达梦 连接池优化分析

分析达梦数据库连接使用情况，评估连接池配置与保活策略，输出优化建议。

## 核心能力
- 连接数使用率分析（当前/最大/峰值）
- 空闲连接检测与会话状态分布
- 连接保活策略评估（IDLE_TIME/KEEPALIVE）
- 会话资源消耗分析（内存/CPU）
- 连接来源IP分布分析
- 连接池参数推荐

## 适用场景
- 连接池配置优化
- 空闲连接清理策略
- 连接泄漏排查
- 连接数容量规划

## 禁用场景
- 不修改连接参数
- 不终止连接
- 不修改连接池配置
- 仅产出分析与建议

## 阈值评估表

| 指标 | 正常 | 警告 | 严重 |
|------|------|------|------|
| 连接使用率 | <70% | 70-85% | >85% |
| 空闲连接占比 | <30% | 30-50% | >50% |
| 单IP连接占比 | <30% | 30-60% | >60% |
| 空闲>30min连接数 | 0 | 1-10 | >10 |

## 操作模板

```sql
-- ========== 1. 连接数使用率 ==========
-- 当前会话数与最大连接数
SELECT COUNT(*) AS CUR_SESSIONS,
       SF_GET_PARA_VALUE(1,'MAX_SESSIONS') AS MAX_SESSIONS,
       ROUND(COUNT(*)*100/SF_GET_PARA_VALUE(1,'MAX_SESSIONS'),2) AS USED_PCT
  FROM V$SESSIONS;

-- 会话状态分布
SELECT STATUS, COUNT(*) AS CNT,
       ROUND(COUNT(*)*100/SUM(COUNT(*)) OVER(),2) AS PCT
  FROM V$SESSIONS
 GROUP BY STATUS;

-- ========== 2. 空闲连接检测 ==========
-- 空闲会话列表
SELECT SID, USERNAME, STATUS, LAST_CALL_ET,
       MACHINE, PROGRAM, OSUSER, LOGON_TIME
  FROM V$SESSIONS
 WHERE STATUS = 'INACTIVE'
   AND LAST_CALL_ET > 1800
 ORDER BY LAST_CALL_ET DESC;

-- 空闲连接按用户统计
SELECT USERNAME, COUNT(*) AS IDLE_COUNT,
       MAX(LAST_CALL_ET) AS MAX_IDLE_SEC
  FROM V$SESSIONS
 WHERE STATUS = 'INACTIVE'
 GROUP BY USERNAME
 ORDER BY IDLE_COUNT DESC;

-- ========== 3. 连接保活策略 ==========
-- IDLE_TIME设置
SELECT PROFILE, LIMIT
  FROM DBA_PROFILES
 WHERE RESOURCE_NAME = 'IDLE_TIME';

-- 连接超时参数
SELECT SF_GET_PARA_VALUE(1,'CONNECT_IDLE_TIME') AS CONNECT_IDLE_TIME;

-- ========== 4. 会话资源消耗 ==========
-- 各会话内存使用
SELECT SID, USERNAME, PGA_MEM,
       SQL_ID, STATUS, LAST_CALL_ET
  FROM V$SESSIONS
 WHERE PGA_MEM > 0
 ORDER BY PGA_MEM DESC;

-- 按用户统计内存消耗
SELECT USERNAME, COUNT(*) AS SESS_COUNT,
       SUM(PGA_MEM) AS TOTAL_PGA
  FROM V$SESSIONS
 WHERE USERNAME IS NOT NULL
 GROUP BY USERNAME
 ORDER BY TOTAL_PGA DESC;

-- ========== 5. 连接来源分析 ==========
-- 按IP统计连接数
SELECT CLNT_IP, COUNT(*) AS CONN_COUNT,
       COUNT(DISTINCT USERNAME) AS USER_COUNT
  FROM V$SESSIONS
 WHERE CLNT_IP IS NOT NULL
 GROUP BY CLNT_IP
 ORDER BY CONN_COUNT DESC;

-- 按应用统计连接数
SELECT PROGRAM, COUNT(*) AS CONN_COUNT
  FROM V$SESSIONS
 WHERE PROGRAM IS NOT NULL
 GROUP BY PROGRAM
 ORDER BY CONN_COUNT DESC;

-- ========== 6. 连接趋势分析 ==========
-- 按登录时间统计
SELECT TO_CHAR(LOGON_TIME,'YYYY-MM-DD HH24') AS HOUR,
       COUNT(*) AS CONN_COUNT
  FROM V$SESSIONS
 GROUP BY TO_CHAR(LOGON_TIME,'YYYY-MM-DD HH24')
 ORDER BY HOUR DESC;

-- ========== 7. 连接池参数推荐 ==========
-- 基于当前使用情况的推荐:
-- 最大连接数: 峰值连接数 * 1.5
-- 最小连接数: 平均连接数 * 0.5
-- 空闲超时: 1800秒 (30分钟)
-- 保活间隔: 300秒 (5分钟)

-- 当前参数基线
SELECT SF_GET_PARA_VALUE(1,'MAX_SESSIONS') AS MAX_SESSIONS,
       SF_GET_PARA_VALUE(1,'CONNECT_IDLE_TIME') AS IDLE_TIME;
```

## 优化建议输出

1. **连接数评估**：当前使用率与容量建议
2. **空闲连接治理**：长时间空闲连接清单与清理建议
3. **保活策略**：IDLE_TIME与保活间隔推荐
4. **连接池参数**：最大/最小连接数与超时配置
5. **来源分布**：异常连接来源识别
