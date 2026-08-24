---
name: "db-kingbase-stats-refresh"
description: "Kingbase统计信息刷新与扩展统计维护技能。核心能力：执行ANALYZE刷新表统计信息、CREATE STATISTICS多列统计、非破坏性操作、可回滚。适用场景：优化器因统计信息过期导致选错执行计划时刷新、为倾斜列建立扩展统计提升基数估算。禁用场景：不修改表结构、不修改数据、不重建表、不执行VACUUM FULL。"
version: "v1.0.0"
tags:
  - "db-modify"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "target_table"
    type: "string"
    required: true
    default: ""
    desc: "目标表名（schema.table）"
  - name: "operation"
    type: "string"
    required: false
    default: "analyze"
    desc: "操作类型：analyze/create_stats/drop_stats/all"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 统计信息刷新与扩展统计维护

> 执行 ANALYZE 刷新表统计信息，创建/删除扩展统计（CREATE STATISTICS 多列统计），低峰期运行，非破坏性，可回滚。不修改表结构、不修改数据、不重建表。

---

## 一、统计信息维护推理框架

```
优化器选错执行计划
        |
    分析原因
    /           \
  统计信息过期    列基数估算偏差
  |             |
刷新统计信息    建立扩展统计
  |             |
ANALYZE TABLE   CREATE STATISTICS
  |             |
验证执行计划    验证基数估算
  |             |
回滚（自动恢复）
```

### 1.1 统计信息维护操作矩阵

| 操作 | 命令 | 锁级别 | 影响写 | 回滚 | 适用场景 |
|------|------|--------|--------|------|----------|
| 刷新表统计 | ANALYZE TABLE | 1级共享 | 不阻塞 | 自动恢复 | 统计信息过期 |
| 刷新Schema统计 | ANALYZE SCHEMA | 1级共享 | 不阻塞 | 自动恢复 | 全库统计刷新 |
| 创建多列统计 | CREATE STATISTICS | 1级 | 不阻塞 | DROP STATISTICS | 列相关性 |
| 创建直方图 | CREATE STATISTICS | 1级 | 不阻塞 | DROP STATISTICS | 倾斜列 |
| 删除扩展统计 | DROP STATISTICS | 无锁 | 不阻塞 | CREATE STATISTICS | 清理无用统计 |

---

## 二、变更前检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 表是否存在 | information_schema.tables | 存在 |
| 表大小评估 | sys_total_relation_size | 大表建议低峰期 |
| 当前统计信息 | sys_stats | 检查是否过期 |
| 复制延迟 | sys_stat_replication | 无严重延迟 |
| 活跃连接 | sys_stat_activity | 低峰期 |

### 2.1 检查当前统计信息状态

```sql
-- 检查统计信息最后更新时间
SELECT
    schemaname,
    relname AS table_name,
    last_analyze,
    last_autoanalyze,
    n_mod_since_analyze,
    round(n_mod_since_analyze::numeric / nullif(n_live_tup, 0) * 100, 2) AS mod_pct
FROM sys_stat_user_tables
WHERE relname = '{target_table}';

-- 检查列级统计信息
SELECT
    attname AS column_name,
    n_distinct,
    most_common_vals,
    most_common_freqs,
    histogram_bounds
FROM sys_stats
WHERE tablename = '{target_table}'
ORDER BY attname;

-- 检查扩展统计
SELECT
    schemaname,
    stxname AS stats_name,
    sys_get_statistics_extdef(stxrelid) AS definition,
    stxkind
FROM sys_stat_ext
WHERE stxrelid = '{target_table}'::regclass;
```

---

## 三、刷新统计信息

### 3.1 表级ANALYZE

```sql
-- 刷新单表统计信息（默认采样）
ANALYZE {schema}.{table};

-- 指定采样比例（大表可降低采样率）
ANALYZE {schema}.{table} (estimate_percent = 10);

-- 指定列刷新统计（只刷新特定列）
ANALYZE {schema}.{table} ({column1}, {column2});

-- 全Schema统计刷新（低峰期）
ANALYZE {schema};

-- 记录回滚信息
-- ANALYZE是非破坏性操作，统计信息会随数据变化自动更新
-- 回滚方式：等待autovacuum自动更新统计信息
```

### 3.2 变更后验证

```sql
-- 验证统计信息已更新
SELECT
    schemaname,
    relname,
    last_analyze,
    n_mod_since_analyze
FROM sys_stat_user_tables
WHERE relname = '{target_table}';

-- 验证执行计划是否改善
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM {schema}.{table} WHERE {column} = {value};
```

---

## 四、创建扩展统计

### 4.1 多列相关性统计

```sql
-- 场景：WHERE条件同时过滤多个列，但优化器低估行数
-- 创建多列统计（函数依赖性）
CREATE STATISTICS {stats_name} (dependencies)
ON {column1}, {column2}, {column3}
FROM {schema}.{table};

-- 回滚
-- DROP STATISTICS {stats_name};
```

### 4.2 多列NDistinct统计

```sql
-- 场景：GROUP BY多列，优化器高估行数
-- 创建NDistinct统计
CREATE STATISTICS {stats_name}_ndistinct (ndistinct)
ON {column1}, {column2}
FROM {schema}.{table};

-- 回滚
-- DROP STATISTICS {stats_name}_ndistinct;
```

### 4.3 直方图（MCV）统计

```sql
-- 场景：倾斜列值分布不均匀
-- 创建MCV统计
CREATE STATISTICS {stats_name}_mcv (mcv)
ON {column1}
FROM {schema}.{table};

-- 回滚
-- DROP STATISTICS {stats_name}_mcv;
```

### 4.4 综合统计

```sql
-- 创建多种扩展统计（一次创建多种类型）
CREATE STATISTICS {stats_name}_all (dependencies, ndistinct, mcv)
ON {column1}, {column2}, {column3}
FROM {schema}.{table};

-- 验证统计已生效
ANALYZE {schema}.{table};

SELECT
    schemaname,
    stxname,
    stxkind,
    sys_get_statistics_extdef(stxrelid) AS definition
FROM sys_stat_ext
WHERE stxrelid = '{target_table}'::regclass;
```

---

## 五、安全边界

| 禁止项 | 原因 |
|--------|------|
| VACUUM FULL | 需4级排他锁，阻塞所有读写 |
| REINDEX（非CONCURRENTLY） | 需排他锁 |
| ALTER TABLE（结构变更） | 非本技能范围 |
| UPDATE/DELETE | 非本技能范围 |
| CLUSTER | 需排他锁 |

---

## 六、输出示例

```json
{
  "skill": "db-kingbase-stats-refresh",
  "table": "{schema}.{table}",
  "operation": "analyze + create_stats",
  "actions": [
    "ANALYZE {schema}.{table}",
    "CREATE STATISTICS {stats_name} (dependencies) ON col1, col2 FROM {schema}.{table}"
  ],
  "rollback": [
    "DROP STATISTICS {stats_name}",
    "统计信息随autovacuum自动恢复"
  ],
  "safe": true
}
```

---

## 七、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-stats-refresh:
- "统计信息" / "ANALYZE" / "刷新统计"
- "执行计划选错" / "优化器选错索引" / "基数估算偏差"
- "CREATE STATISTICS" / "扩展统计" / "多列统计"
- "直方图" / "MCV" / "NDistinct" / "函数依赖"
```
