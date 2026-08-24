---
name: "db-kingbase-qps-monitor"
description: "Kingbase性能指标监控与告警查询技能。核心能力：实时QPS/TPS统计、连接数/线程数监控、Shared Buffer命中率监控、表缓存统计、临时文件/排序/连接内存使用、告警阈值配置查询。适用场景：性能指标实时监控、资源使用率检查、告警规则查询、故障应急指标采集。禁用场景：不修改告警阈值。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
  - name: "metric_type"
    type: "string"
    required: false
    default: ""
    desc: "指标类型：qps/tps/connection/buffer/memory（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 性能指标监控与告警查询

> 负责Kingbase性能指标的实时监控与告警查询：QPS/TPS统计、连接数监控、Shared Buffer命中率、表缓存统计、内存使用、告警阈值配置。本技能以查询为主，支持可控轻量变更，包括临时表大小限制微调、排序缓冲区调整、连接数限制微调。

---

## 一、推理框架：性能监控链

```
用户需要性能监控/告警查询
    |
    v
[步骤1] 按metric_type分类采集
    | qps/tps → 数据库统计视图
    | connection → 活动连接视图
    | buffer → Buffer命中率与IO统计
    | memory → 内存使用与临时文件
    v
[步骤2] 对比阈值评估
    | 正常 / 警告 / 严重
    v
[步骤3] 输出监控报告与建议（不修改阈值配置）
```

---

## 二、参数查询与优化建议

本技能为"查询与监控"定位能力，不执行任何参数变更（如 ALTER SYSTEM SET work_mem / maintenance_work_mem / max_connections）。对内存、连接数等参数仅查询当前值并给出优化建议，由 DBA 在变更窗口自行实施。

### 二.1 内存参数查询与建议

```sql
-- 查询当前 work_mem / maintenance_work_mem 配置
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name IN ('work_mem', 'maintenance_work_mem');
```

建议：
- 若排序/哈希类查询频繁落盘（临时文件多、temp_files 偏高），可酌情调大 work_mem；该值按并发会话放大，需评估总内存，由 DBA 在变更窗口执行（reload 生效）。
- 大表维护（VACUUM、CREATE INDEX）缓慢时，可临时调大 maintenance_work_mem；属会话/维护级操作，建议由 DBA 评估后实施。

### 二.2 连接数参数查询与建议

```sql
-- 查询当前连接数配置
SELECT name, setting FROM sys_settings WHERE name IN ('max_connections', 'superuser_reserved_connections');

-- 查询当前连接数
SELECT COUNT(*) AS current_conn FROM sys_stat_activity;
```

建议：
- 若 current_conn 长期逼近 max_connections，建议评估扩容或使用连接池；max_connections 变更需重启生效，由 DBA 在变更窗口执行。

---

## 三、QPS/TPS 统计

```sql
-- 查看数据库级统计（自上次重置以来的累积值）
SELECT datname,
       xact_commit + xact_rollback AS total_xact,
       xact_commit,
       xact_rollback,
       blks_read,
       blks_hit,
       ROUND(blks_hit::numeric / NULLIF(blks_read + blks_hit, 0) * 100, 2) AS cache_hit_pct
FROM sys_stat_database
WHERE datname NOT IN ('template0', 'template1');

-- 计算QPS（需两次采样对比，以下为单次快照）
SELECT datname, tup_returned, tup_fetched, tup_inserted, tup_updated, tup_deleted
FROM sys_stat_database
WHERE datname = current_database();
```

---

## 四、连接数/线程数监控

```sql
-- 查看当前连接统计
SELECT datname, usename, state, COUNT(*) AS conn_count
FROM sys_stat_activity
WHERE backend_type = 'client backend'
GROUP BY datname, usename, state
ORDER BY conn_count DESC;

-- 查看活跃/空闲连接
SELECT state, COUNT(*) AS count
FROM sys_stat_activity
WHERE backend_type = 'client backend'
GROUP BY state;

-- 查看等待事件分布
SELECT wait_event_type, wait_event, COUNT(*) AS count
FROM sys_stat_activity
WHERE wait_event_type IS NOT NULL
GROUP BY wait_event_type, wait_event
ORDER BY count DESC;
```

---

## 五、Shared Buffer命中率

```sql
-- 查看Buffer命中率
SELECT datname,
       blks_hit,
       blks_read,
       ROUND(blks_hit::numeric / NULLIF(blks_read + blks_hit, 0) * 100, 2) AS hit_ratio
FROM sys_stat_database
WHERE datname NOT IN ('template0', 'template1')
ORDER BY hit_ratio ASC;

-- 查看表级Buffer命中率
SELECT schemaname, relname,
       heap_blks_hit,
       heap_blks_read,
       ROUND(heap_blks_hit::numeric / NULLIF(heap_blks_read + heap_blks_hit, 0) * 100, 2) AS hit_ratio
FROM sys_statio_user_tables
ORDER BY heap_blks_read DESC
LIMIT 20;
```

---

## 六、后台写入统计

```sql
-- 查看后台写入统计
SELECT checkpoints_timed,
       checkpoints_req,
       checkpoint_write_time,
       checkpoint_sync_time,
       buffers_checkpoint,
       buffers_clean,
       buffers_backend,
       buffers_backend_fsync,
       maxwritten_clean,
       stats_reset
FROM sys_stat_bgwriter;
```

---

## 七、内存与临时文件使用

```sql
-- 查看临时文件统计
SELECT datname,
       temp_files,
       ROUND(temp_bytes::numeric / 1024 / 1024, 2) AS temp_mb
FROM sys_stat_database
WHERE temp_files > 0
ORDER BY temp_bytes DESC;

-- 查看当前活跃查询的内存使用（近似）
SELECT pid, usename, datname, query,
       ROUND(sys_total_relation_size(relid)::numeric / 1024 / 1024, 2) AS rel_mb
FROM sys_stat_activity
LEFT JOIN sys_stat_user_tables ON schemaname || '.' || relname = query
WHERE state = 'active'
  AND query NOT LIKE '%sys_stat%'
LIMIT 20;
```

---

## 八、版本兼容性说明（V8R6 vs V9）

Kingbase V8R6 与 V9 版本在性能监控系统视图上存在差异，QPS监控时请注意：

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_statements 列名 | total_time / mean_time | total_exec_time / mean_exec_time | V9重命名了时间相关列 |
| sys_stat_statements 列名 | stddev_time | stddev_exec_time | V9重命名了标准差列 |
| sys_stat_wal 视图 | 不存在 | 存在 | V9新增WAL统计视图 |
| sys_stat_bgwriter 列 | 基础列 | 新增checkpoint_write_time等 | V9增强了后台写入统计列 |

**适配策略**：
- 性能统计查询涉及 sys_stat_statements 时需根据版本选择时间列
- V8R6 使用 total_time / mean_time / stddev_time
- V9 使用 total_exec_time / mean_exec_time / stddev_exec_time
- sys_stat_database（QPS/TPS统计）两版本基本兼容
- sys_stat_bgwriter 两版本核心列兼容，V9新增更多统计维度
- sys_stat_wal 仅在V9可用，用于WAL生成速率监控

**版本检测SQL**：
```sql
-- 获取Kingbase版本
SELECT version();

-- 检查sys_stat_statements列名（判断V8R6还是V9风格）
SELECT column_name 
FROM information_schema.columns 
WHERE table_name = 'sys_stat_statements' 
  AND column_name LIKE '%time%'
ORDER BY column_name;
```

## 九、异常处理

- 若查询执行失败，捕获异常并提示用户检查实例连接与权限，不向上抛出原始堆栈信息。
- 性能指标查询应尽量在3秒内完成，避免长时间持有统计视图。
- 本技能以查询与监控为主，不执行任何参数变更（ALTER SYSTEM 等）。所有优化建议由 DBA 在变更窗口自行实施。

---

> 适用场景：性能指标实时监控、资源使用率检查、告警规则查询、故障应急指标采集
