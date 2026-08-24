---
name: "db-kingbase-parameter-tune"
description: "Kingbase参数优化与调优技能。核心能力：关键参数分析、参数优化建议生成、参数变更影响评估、参数基线对比、autovacuum调优、内存参数调优。适用场景：参数优化建议、性能瓶颈参数排查、参数基线评估、autovacuum策略调整。禁用场景：不直接执行需重启的核心参数修改、不修改实例启动配置。"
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
  - name: "tune_scope"
    type: "string"
    required: false
    default: "all"
    desc: "调优范围：memory/wal/vacuum/connection/all"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 参数优化与调优技能

> 负责Kingbase数据库参数的分析、优化建议生成与变更影响评估。本技能对可reload的参数提供调整方案，对需重启的核心参数提供评估建议。

---

## 〇、Kingbase配置文件命名说明

> ⚠️ **重要**: Kingbase的配置文件命名与PostgreSQL不同！

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件(ALTER SYSTEM) | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

```sql
SELECT name, setting FROM sys_settings WHERE name = 'data_directory';
```

> ALTER SYSTEM修改的参数存储在`kingbase.auto.conf`中。

---

## 一、推理框架：参数调优决策链

```
需要参数优化
    |
    v
[步骤1] 采集当前参数
    | sys_settings + SHOW
    v
[步骤2] 业务负载分析
    | 内存/连接/WAL/Vacuum
    v
[步骤3] 基线对比
    | vs 业务规模/硬件配置
    v
[步骤4] 输出优化建议
    | 标注生效方式（reload/restart）
    v
[步骤5] 提供回滚方案
```

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 当前参数值 | SHOW <参数名>; | 记录变更前值 |
| 参数生效方式 | SELECT context FROM sys_settings WHERE name='<参数>'; | 确认reload或restart |
| 实例状态 | sys_stat_activity | 实例正常运行 |
| 业务低峰期 | 活跃连接数 | 低峰期执行 |

### 2.2 内存参数调优

#### 2.2.1 shared_buffers 调优

```sql
-- 查看当前值
SHOW shared_buffers;
SELECT setting, unit, short_desc FROM sys_settings WHERE name = 'shared_buffers';

-- 推荐值: 系统内存的 25%
-- 例如 64GB内存 → 16GB
-- ALTER SYSTEM SET shared_buffers = '16GB';
-- SELECT sys_reload_conf();
-- 注意: 需重启实例生效
```

**回滚**：
```sql
-- ALTER SYSTEM SET shared_buffers = '<原值>';
-- SELECT sys_reload_conf();
```

#### 2.2.2 work_mem 调优

```sql
-- 查看当前值
SHOW work_mem;

-- 推荐值: (总内存 * 0.25) / 最大并发查询数
-- 例如 16GB shared_buffers, 100并发 → 40MB
-- ALTER SYSTEM SET work_mem = '40MB';
-- SELECT sys_reload_conf();
-- 立即生效
```

#### 2.2.3 maintenance_work_mem 调优

```sql
-- 推荐值: max(2GB, shared_buffers/8)
SHOW maintenance_work_mem;
-- ALTER SYSTEM SET maintenance_work_mem = '2GB';
-- SELECT sys_reload_conf();
```

#### 2.2.4 effective_cache_size 调优

```sql
-- 推荐值: 系统内存的 50-75%
SHOW effective_cache_size;
-- ALTER SYSTEM SET effective_cache_size = '48GB';
-- SELECT sys_reload_conf();
```

### 2.3 WAL参数调优

#### 2.3.1 wal_buffers 调优

```sql
SHOW wal_buffers;
-- 推荐: 16MB (shared_buffers的1/32，或16MB取大)
-- ALTER SYSTEM SET wal_buffers = '16MB';
-- 需重启
```

#### 2.3.2 checkpoint_completion_target

```sql
SHOW checkpoint_completion_target;
-- 推荐: 0.9
-- ALTER SYSTEM SET checkpoint_completion_target = 0.9;
-- SELECT sys_reload_conf();
```

#### 2.3.3 max_wal_size 调优

```sql
SHOW max_wal_size;
-- 推荐: 4GB-16GB (根据写入量)
-- ALTER SYSTEM SET max_wal_size = '8GB';
-- SELECT sys_reload_conf();
```

#### 2.3.4 min_wal_size

```sql
SHOW min_wal_size;
-- 推荐: 1GB-2GB
-- ALTER SYSTEM SET min_wal_size = '2GB';
-- SELECT sys_reload_conf();
```

### 2.4 Autovacuum参数调优

#### 2.4.1 autovacuum 启用

```sql
SHOW autovacuum;
-- 推荐: on
-- ALTER SYSTEM SET autovacuum = on;
-- SELECT sys_reload_conf();
```

#### 2.4.2 autovacuum_vacuum_scale_factor

```sql
SHOW autovacuum_vacuum_scale_factor;
-- 推荐: 0.05-0.1 (大量更新表降为0.02)
-- ALTER SYSTEM SET autovacuum_vacuum_scale_factor = 0.05;
-- SELECT sys_reload_conf();
```

#### 2.4.3 autovacuum_vacuum_cost_limit

```sql
SHOW autovacuum_vacuum_cost_limit;
-- 推荐: 1000-2000
-- ALTER SYSTEM SET autovacuum_vacuum_cost_limit = 1000;
-- SELECT sys_reload_conf();
```

#### 2.4.4 autovacuum_max_workers

```sql
SHOW autovacuum_max_workers;
-- 推荐: CPU核数/2 (4-8)
-- ALTER SYSTEM SET autovacuum_max_workers = 4;
-- 需重启
```

### 2.5 连接参数调优

#### 2.5.1 max_connections

```sql
SHOW max_connections;
-- 推荐: 200-500 (建议配合连接池使用)
-- ALTER SYSTEM SET max_connections = 300;
-- 需重启
```

#### 2.5.2 idle_in_transaction_session_timeout

```sql
SHOW idle_in_transaction_session_timeout;
-- 推荐: 5min-10min
-- ALTER SYSTEM SET idle_in_transaction_session_timeout = '10min';
-- SELECT sys_reload_conf();
```

### 2.6 变更后验证

```sql
-- 验证参数已生效
SELECT name, setting, context FROM sys_settings
WHERE name IN ('shared_buffers', 'work_mem', 'max_wal_size', 'autovacuum')
ORDER BY name;

-- 验证配置重载
SELECT sys_reload_conf();
```

---

## 三、参数基线分析

### 3.1 关键参数全景查询

```sql
-- 内存相关
SELECT name, setting, unit FROM sys_settings
WHERE name IN (
    'shared_buffers', 'work_mem', 'maintenance_work_mem',
    'effective_cache_size', 'wal_buffers', 'temp_buffers'
)
ORDER BY name;

-- WAL相关
SELECT name, setting, unit FROM sys_settings
WHERE name IN (
    'wal_level', 'wal_buffers', 'max_wal_size', 'min_wal_size',
    'checkpoint_completion_target', 'max_wal_senders'
)
ORDER BY name;

-- Autovacuum相关
SELECT name, setting, unit FROM sys_settings
WHERE name LIKE 'autovacuum%' ORDER BY name;

-- 连接相关
SELECT name, setting, unit FROM sys_settings
WHERE name IN (
    'max_connections', 'superuser_reserved_connections',
    'idle_in_transaction_session_timeout'
)
ORDER BY name;

-- 查询参数上下文（判断reload/restart）
SELECT name, setting, context, vartype
FROM sys_settings
WHERE name IN ('shared_buffers', 'max_connections', 'work_mem', 'wal_buffers', 'autovacuum_max_workers')
ORDER BY name;
```

### 3.2 业务规模与参数匹配评估

```sql
-- 系统内存评估（PostgreSQL风格）
-- 注: 实际需查询OS级别 sysinfo，Kingbase提供:

-- 数据库规模
SELECT sys_size_pretty(sum(sys_database_size(datname))) AS total_db_size
FROM sys_database WHERE datallowconn = true;

-- 表数量
SELECT count(*) AS user_table_count
FROM sys_tables WHERE schemaname = 'public';

-- 当前最大连接数使用率
SELECT count(*) AS used_conn,
       (SELECT setting::int FROM sys_settings WHERE name='max_connections') AS max_conn,
       ROUND(count(*)::numeric / (SELECT setting::int FROM sys_settings WHERE name='max_connections') * 100, 2) AS usage_pct
FROM sys_stat_activity;
```

---

## 四、参数调优建议生成

### 4.1 内存参数建议公式

| 参数 | 建议公式 | 备注 |
|-----|---------|------|
| shared_buffers | 系统内存 × 25% | 16GB-32GB |
| effective_cache_size | 系统内存 × 75% | OS缓存估算 |
| work_mem | (shared_buffers × 0.25) / max_concurrent_queries | 默认4MB-64MB |
| maintenance_work_mem | max(2GB, shared_buffers/8) | VACUUM/INDEX使用 |
| wal_buffers | 16MB | 写密集型可调大 |

### 4.2 WAL参数建议公式

| 参数 | 建议值 | 备注 |
|-----|-------|------|
| max_wal_size | 4GB-16GB | 写密集型可调大 |
| min_wal_size | 1GB-2GB | |
| checkpoint_completion_target | 0.9 | 减少checkpoint IO峰值 |
| wal_compression | on | V8R6+/V9支持 |

### 4.3 autovacuum调优建议

| 场景 | 参数建议 |
|-----|---------|
| 高频更新大表 | autovacuum_vacuum_scale_factor=0.02, autovacuum_max_workers=6 |
| 默认配置 | autovacuum_vacuum_scale_factor=0.05, autovacuum_max_workers=3 |
| 写少读多 | autovacuum_vacuum_scale_factor=0.1, autovacuum_max_workers=2 |

---

## 五、版本兼容性说明（V8R6 vs V9）

| 项目 | V8R6 | V9 | 说明 |
|-----|-----|-----|------|
| wal_keep_segments | ✅ 使用 | 已弃用 | V9改用wal_keep_size |
| wal_keep_size | 部分支持 | ✅ 使用 | V9新参数 |
| max_slot_wal_keep_size | 部分支持 | ✅ 使用 | V9新参数 |
| 内存参数 | 完整支持 | 完整支持 | 命名一致 |
| autovacuum | 完整支持 | 增强支持 | V9新增更多autovacuum参数 |
| wal_compression | 支持 | 支持 | 压缩算法略有不同 |

**V8R6 → V9 升级注意**：
- `wal_keep_segments` 替换为 `wal_keep_size`（单位转换）
- 部分autovacuum参数默认值变化
- 共享内存相关参数可能需要重新计算

---

## 六、推理总结

本技能聚焦Kingbase参数优化。核心能力：

1. **参数分析**：关键参数全景查询与基线对比
2. **优化建议**：基于业务规模/硬件配置的参数推荐
3. **变更执行**：reload类参数直接生效，restart类参数提供方案
4. **回滚保障**：所有变更均有明确回滚SQL

**变更能力边界**：
- ✅ 可执行：reload类参数即时调整
- ⚠️ 提供方案：restart类参数需DBA评估维护窗口
- ❌ 不执行：破坏性配置变更

> **适用场景**: 参数调优建议、性能瓶颈参数排查、autovacuum策略优化
