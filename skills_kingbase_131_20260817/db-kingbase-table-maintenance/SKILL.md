---
name: "db-kingbase-table-maintenance"
description: "Kingbase表级维护技能。核心能力：表膨胀检测与治理、autovacuum调优、手动VACUUM/ANALYZE执行、统计信息更新、表碎片评估。适用场景：表膨胀治理、统计信息更新、autovacuum策略调整、VACUUM FULL方案评估。禁用场景：不直接执行大表VACUUM FULL（建议分批或rebuild）。"
version: "v1.0.0"
tags:
  - "db-modify"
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
  - name: "schema_name"
    type: "string"
    required: false
    default: "public"
    desc: "Schema名称（默认public）"
  - name: "table_name"
    type: "string"
    required: false
    default: ""
    desc: "表名（可选）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 表级维护技能

> 负责Kingbase数据库表级维护工作：表膨胀检测、autovacuum调优、手动VACUUM/ANALYZE执行、统计信息更新。

---

## 〇、Kingbase配置文件命名说明

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

---

## 一、推理框架：表维护决策链

```
表维护需求
    |
    v
[步骤1] 识别问题表
    | 死元组比例 / 膨胀率 / 统计信息陈旧
    v
[步骤2] 选择维护策略
    | VACUUM / ANALYZE / VACUUM FULL / 重建
    v
[步骤3] 评估风险
    | 表大小 / 锁影响 / 业务影响
    v
[步骤4] 执行维护（可中断）
```

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 表大小 | sys_total_relation_size | 评估维护窗口 |
| 死元组比例 | sys_stat_user_tables | 确认维护必要性 |
| 活动事务 | sys_stat_activity | 业务低峰期 |
| 当前锁 | sys_locks | 无长持锁 |

### 2.2 VACUUM执行

#### 2.2.1 普通VACUUM（不锁表）

```sql
-- 单表VACUUM
VACUUM (VERBOSE, ANALYZE) <schema_name>.<table_name>;

-- 仅VACUUM不ANALYZE
VACUUM (VERBOSE) <schema_name>.<table_name>;

-- 全库VACUUM（慎用）
VACUUM (VERBOSE);
```

#### 2.2.2 VACUUM FULL（锁表，慎用）

```sql
-- 需 ACCESS EXCLUSIVE LOCK，会长时间阻塞
-- 建议：仅对小表(<1GB)执行，大表考虑rebuild

-- 步骤1：评估空间回收
SELECT schemaname, relname,
       n_live_tup, n_dead_tup,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS size
FROM sys_stat_user_tables
WHERE schemaname = '<schema_name>' AND relname = '<table_name>';

-- 步骤2：执行（需维护窗口）
-- VACUUM FULL <schema_name>.<table_name>;

-- 步骤3：验证空间回收
SELECT sys_size_pretty(sys_total_relation_size('<schema_name>.<table_name>')) AS size_after;
```

#### 2.2.3 重建大表（避免VACUUM FULL长时间锁）

```sql
-- 方案：创建新表 → 拷贝数据 → 切换
-- 1. 创建新表结构
CREATE TABLE <schema_name>.<table_name>_new (LIKE <schema_name>.<table_name> INCLUDING ALL);

-- 2. 拷贝数据（分批）
INSERT INTO <schema_name>.<table_name>_new
SELECT * FROM <schema_name>.<table_name>;

-- 3. 切换表名（在维护窗口）
-- BEGIN;
-- ALTER TABLE <schema_name>.<table_name> RENAME TO <table_name>_old;
-- ALTER TABLE <schema_name>.<table_name>_new RENAME TO <table_name>;
-- DROP TABLE <schema_name>.<table_name>_old;
-- COMMIT;
```

### 2.3 ANALYZE执行

```sql
-- 单表ANALYZE（更新统计信息）
ANALYZE (VERBOSE) <schema_name>.<table_name>;

-- 全库ANALYZE
ANALYZE (VERBOSE);

-- 指定采样率（更精确统计）
ANALYZE <schema_name>.<table_name>;
-- 默认采样率: alter table ... SET STATISTICS 或 default_statistics_target
```

### 2.4 autovacuum调优

#### 2.4.1 全局autovacuum参数

```sql
-- 全局autovacuum
SHOW autovacuum;
SHOW autovacuum_max_workers;
SHOW autovacuum_naptime;
SHOW autovacuum_vacuum_scale_factor;
SHOW autovacuum_analyze_scale_factor;
SHOW autovacuum_vacuum_cost_limit;
SHOW autovacuum_vacuum_cost_delay;

-- 推荐配置
-- ALTER SYSTEM SET autovacuum = on;
-- ALTER SYSTEM SET autovacuum_max_workers = 4;  -- 需重启
-- ALTER SYSTEM SET autovacuum_vacuum_scale_factor = 0.05;
-- ALTER SYSTEM SET autovacuum_analyze_scale_factor = 0.05;
-- SELECT sys_reload_conf();
```

#### 2.4.2 单表autovacuum定制

```sql
-- 高频更新大表 - 调低scale_factor，更频繁vacuum
ALTER TABLE <schema_name>.<table_name> SET (
    autovacuum_enabled = true,
    autovacuum_vacuum_scale_factor = 0.02,  -- 默认0.2
    autovacuum_analyze_scale_factor = 0.01,
    autovacuum_vacuum_cost_limit = 2000
);

-- 验证表级autovacuum设置
SELECT relname, reloptions
FROM sys_class
WHERE relname = '<table_name>';
```

### 2.5 变更后验证

```sql
-- 验证死元组清理
SELECT schemaname, relname, n_live_tup, n_dead_tup,
       last_vacuum, last_autovacuum,
       last_analyze, last_autoanalyze
FROM sys_stat_user_tables
WHERE schemaname = '<schema_name>' AND relname = '<table_name>';

-- 验证统计信息更新
SELECT relname, last_analyze, last_autoanalyze
FROM sys_stat_user_tables
WHERE schemaname = '<schema_name>' AND relname = '<table_name>';
```

---

## 三、查询/操作SQL章节

### 3.1 表膨胀检测

```sql
-- TOP 20 死元组比例最高的表
SELECT schemaname, relname,
       n_live_tup, n_dead_tup,
       ROUND(n_dead_tup::numeric / NULLIF(n_live_tup + n_dead_tup, 0) * 100, 2) AS dead_pct,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS total_size,
       sys_size_pretty(sys_relation_size(schemaname || '.' || relname)) AS table_size
FROM sys_stat_user_tables
WHERE n_dead_tup > 1000
ORDER BY n_dead_tup DESC
LIMIT 20;
```

### 3.2 表碎片评估

```sql
-- 评估表碎片（实际数据 vs 占用空间）
SELECT schemaname, relname,
       n_live_tup,
       sys_size_pretty(sys_relation_size(schemaname || '.' || relname)) AS table_size,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS total_size_with_idx,
       -- 估算平均行长
       CASE WHEN n_live_tup > 0
            THEN ROUND(sys_relation_size(schemaname || '.' || relname)::numeric / n_live_tup)
            ELSE 0 END AS avg_row_bytes
FROM sys_stat_user_tables
WHERE n_live_tup > 10000
ORDER BY sys_relation_size(schemaname || '.' || relname) DESC
LIMIT 20;
```

### 3.3 统计信息陈旧检测

```sql
-- 长时间未ANALYZE的表
SELECT schemaname, relname,
       n_live_tup, n_mod_since_analyze,
       ROUND(n_mod_since_analyze::numeric / NULLIF(n_live_tup, 0) * 100, 2) AS change_pct,
       last_analyze, last_autoanalyze
FROM sys_stat_user_tables
WHERE n_live_tup > 1000
  AND (last_analyze IS NULL
       OR last_analyze < current_timestamp - interval '7 days')
ORDER BY n_mod_since_analyze DESC NULLS LAST
LIMIT 20;
```

### 3.4 全局autovacuum状态

```sql
-- 当前autovacuum worker
SELECT count(*) AS autovacuum_workers
FROM sys_stat_activity
WHERE backend_type = 'autovacuum worker';

-- autovacuum执行历史
SELECT datname, schemaname, relname,
       n_ins_since_vacuum, n_dead_tup
FROM sys_stat_user_tables
WHERE n_dead_tup > 0
ORDER BY n_dead_tup DESC
LIMIT 10;
```

---

## 四、表维护策略建议

### 4.1 死元组治理

| dead_pct | 推荐动作 |
|---------|---------|
| < 5% | 观察，等autovacuum |
| 5%-15% | 调整autovacuum_scale_factor |
| 15%-30% | 立即手动VACUUM（不锁表） |
| > 30% | VACUUM FULL（维护窗口）或rebuild |

### 4.2 统计信息治理

| 场景 | 推荐动作 |
|-----|---------|
| 计划查询慢 | 立即ANALYZE |
| 数据大量变更后 | 立即ANALYZE |
| 定期维护 | 每周ANALYZE高频表 |
| autovacuum已开启 | 观察`last_autoanalyze` |

### 4.3 表膨胀治理

| 场景 | 推荐方案 |
|-----|---------|
| 死元组<15% | 调优autovacuum |
| 死元组>30%，表<1GB | VACUUM FULL（维护窗口） |
| 死元组>30%，表>1GB | rebuild方案 |
| 索引膨胀 | REINDEX CONCURRENTLY |

---

## 五、版本兼容性说明

| 项目 | V8R6 | V9 | 说明 |
|-----|-----|-----|------|
| VACUUM | 完整支持 | 完整支持 | 兼容 |
| VACUUM FULL | 完整支持 | 完整支持 | 兼容 |
| ANALYZE | 完整支持 | 完整支持 | 兼容 |
| autovacuum | 完整支持 | 增强支持 | V9更多autovacuum参数 |
| 表级autovacuum配置 | 支持 | 支持 | 兼容 |

---

## 六、推理总结

本技能聚焦Kingbase表级维护。核心能力：

1. **表膨胀治理**：检测、评估、VACUUM/REBUILD方案
2. **统计信息更新**：ANALYZE执行、自动更新监控
3. **autovacuum调优**：全局配置 + 表级定制
4. **维护策略**：根据死元组比例和表大小提供建议

**变更能力边界**：
- ✅ 可执行：VACUUM/ANALYZE（不锁表）
- ⚠️ 提供方案：VACUUM FULL / rebuild（需维护窗口）
- ✅ 可执行：表级autovacuum配置调整

> **适用场景**: 表膨胀治理、统计信息更新、autovacuum调优
