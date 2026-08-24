---


name: "db-dm-basic-check"
description: "达梦数据库基础巡检与健康检查技能（只读）。核心能力：10维度健康指标采集（会话、Buffer缓存、锁、数据守护、表空间、安全、归档、性能、参数、告警）并对照统一阈值表分级评估，输出结构化巡检报告。适用场景：实例健康巡检、交付前检查、周期性健康评估。禁用场景：不执行任何写操作、不修改配置、自包含。"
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
update_time: "2026-08-14"
---
# 达梦数据库基础巡检与健康检查

> 以只读方式对达梦实例执行多维度健康巡检，采集指标、对照统一阈值表分级评估、输出结构化报告。自包含。

## 核心能力
- 单一职责：基础巡检 + 报告。采集 10 维度指标，输出 ok/warning/critical 分级报告。

## 禁用场景
- 不执行任何写操作、不修改配置参数、自包含、单次执行 ≤3s。

## 10 维度巡检采集 SQL

```sql
-- 1. 会话使用率
SELECT COUNT(*) AS current_sessions,
       SF_GET_PARA_VALUE(2,'MAX_SESSIONS') AS max_sessions
FROM v$sessions;

-- 2. 锁等待数
SELECT COUNT(*) AS wait_count FROM v$lock WHERE BLOCKED=1;

-- 3. 长事务数
SELECT COUNT(*) AS long_trx_count FROM v$trsessions
WHERE DATEDIFF(SECOND, START_TIME, NOW()) > 60;

-- 4. 慢SQL数
SELECT COUNT(*) AS slow_sql_count FROM v$sqlstat WHERE ELAPSED_TIME > 1000000;

-- 5. 死锁次数
SELECT NAME, VAL FROM v$sysstat WHERE NAME LIKE '%deadlock%';

-- 6. Buffer缓存命中率
SELECT ROUND(
    (1 - PHY_READ_CNT / NULLIF(SES_READ_CNT, 0)) * 100, 2
) AS cache_hit_pct FROM v$bufferpool;

-- 7. 表空间使用率
SELECT TABLESPACE_NAME,
       ROUND(SUM(BYTES)/1024/1024/1024, 2) AS used_gb,
       ROUND(SUM(MAXBYTES)/1024/1024/1024, 2) AS max_gb
FROM DBA_DATA_FILES GROUP BY TABLESPACE_NAME ORDER BY used_gb DESC;

-- 8. 归档空间
SELECT ARCH_TYPE, ARCH_STATUS, ROUND(ARCH_SPACE/1024/1024/1024, 2) AS arch_gb
FROM v$dm_arch;

-- 9. 数据守护状态
SELECT DW_TYPE, DW_MODE, DW_STATUS FROM v$dmwatcher;

-- 10. 告警日志
SELECT * FROM v$RLOGFILE WHERE STATUS != 'ACTIVE';
```

## 统一阈值评估表

| 检查项 | 警告阈值 | 严重阈值 | 评估方向 |
|--------|---------|---------|---------|
| 会话使用率 | 70% | 85% | 越高越危险 |
| 锁等待数 | 1 | 5 | 越高越危险 |
| 长事务数 | 1 | 3 | 越高越危险 |
| 慢SQL数 | 5 | 20 | 越高越危险 |
| 死锁次数 | 1 | 5 | 越高越危险 |
| Buffer缓存命中率 | 95% | 90% | 越低越危险 |
| 表空间使用率 | 80% | 90% | 越高越危险 |
| 归档空间使用率 | 70% | 85% | 越高越危险 |
| 数据守护状态 | - | ERROR | ERROR=严重 |
| REDO日志状态 | - | INACTIVE | 全INACTIVE=严重 |

## 报告输出模板

```text
# 达梦数据库巡检报告
> 实例: {instance_host}:{instance_port} | 时间: {timestamp}
> 概览: 共检查 N 项 | 严重 X 项 | 警告 Y 项 | 正常 Z 项
```

## 异常处理
- 单条采集失败标记unknown后继续。不输出原始异常堆栈。
