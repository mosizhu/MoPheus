---
name: "db-kingbase-capacity-plan"
description: "Kingbase容量规划与资源评估顾问技能。基于预估QPS、数据量、shared_buffers需求与增长年限（3-5年），建立CPU/内存/磁盘/网络资源模型，输出容量规划与分阶段扩容里程碑。包含shared_buffers计算、WAL空间估算、连接数规划。适用场景：日常运维与故障排查中对应场景的查询/分析与方案输出。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
version: "v1.0.0"
tags:
  - "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标Kingbase实例地址"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---

# Kingbase 容量规划与资源评估

## 一、容量评估输入参数

| 参数 | 说明 | 示例值 |
|------|------|--------|
| 预估QPS | 每秒查询数 | 3,000 |
| 预估TPS | 每秒事务数 | 800 |
| 数据量(初始) | 初始数据大小 | 100 GB |
| 数据增长率 | 月增长率 | 5%/月 |
| 连接数(峰值) | 峰值并发连接 | 500 |
| SLA要求 | 可用性 | 99.9% |
| 增长年限 | 容量规划年限 | 3年 |
| 兼容模式 | Oracle/PG | Oracle |

## 二、CPU 资源规划

### 2.1 CPU 估算模型

```sql
-- 查看当前CPU配置
SELECT setting AS cpu_count
FROM sys_settings
WHERE name = 'max_connections';

-- 查看系统信息
SELECT name, setting FROM sys_settings
WHERE name IN ('max_worker_processes', 'max_parallel_workers',
               'max_parallel_workers_per_gather');

-- 查看当前活跃连接与CPU负载关联
SELECT count(*) AS active_connections,
       count(*) FILTER (WHERE state = 'active') AS active_queries,
       count(*) FILTER (WHERE state = 'idle') AS idle_connections
FROM sys_stat_activity
WHERE datname IS NOT NULL;
```

### 2.2 CPU 规划建议

| 业务类型 | 单核QPS承载 | 推荐CPU核数 | 并行worker配置 |
|---------|------------|------------|---------------|
| OLTP轻量 | 500-800 | QPS/600 × 1.5 | max_parallel_workers_per_gather=2 |
| OLTP中量 | 300-500 | QPS/400 × 1.5 | max_parallel_workers_per_gather=2 |
| OLAP分析 | 100-300 | QPS/200 × 2.0 | max_parallel_workers_per_gather=4 |
| 混合负载 | 200-400 | QPS/300 × 1.8 | max_parallel_workers_per_gather=4 |

## 三、内存资源规划

### 3.1 shared_buffers 计算

```sql
-- 查看当前内存配置
SELECT name, setting, unit, context, source
FROM sys_settings
WHERE name IN ('shared_buffers', 'work_mem', 'maintenance_work_mem',
               'effective_cache_size', 'wal_buffers', 'temp_buffers',
               'max_connections');

-- 查看Buffer Pool命中率
SELECT datname,
       blks_read,
       blks_hit,
       CASE WHEN blks_read + blks_hit > 0
            THEN round(blks_hit::numeric / (blks_read + blks_hit) * 100, 2)
            ELSE 100 END AS hit_ratio_pct
FROM sys_stat_database
WHERE datname IS NOT NULL;
```

### 3.2 内存分配推荐

```
shared_buffers = 物理内存 × 25%（上限不超过32GB）
effective_cache_size = 物理内存 × 75%
work_mem = (shared_buffers / max_connections) / 4
maintenance_work_mem = 物理内存 × 5%（上限2GB）
wal_buffers = min(shared_buffers / 32, 64MB)
```

| 物理内存 | shared_buffers | effective_cache_size | work_mem | maintenance_work_mem | wal_buffers |
|---------|---------------|---------------------|---------|---------------------|-------------|
| 8 GB | 2 GB | 6 GB | 4 MB | 512 MB | 64 MB |
| 16 GB | 4 GB | 12 GB | 8 MB | 1 GB | 64 MB |
| 32 GB | 8 GB | 24 GB | 16 MB | 1 GB | 64 MB |
| 64 GB | 16 GB | 48 GB | 32 MB | 2 GB | 64 MB |
| 128 GB | 32 GB | 96 GB | 64 MB | 2 GB | 64 MB |

## 四、磁盘资源规划

### 4.1 数据增长估算

```sql
-- 查看当前数据库大小
SELECT datname,
       sys_size_pretty(sys_database_size(datname)) AS db_size
FROM sys_database
ORDER BY sys_database_size(datname) DESC;

-- 查看表空间大小
SELECT spcname,
       sys_size_pretty(sys_tablespace_size(oid)) AS tablespace_size
FROM sys_tablespace
WHERE spcname NOT IN ('sys_global', 'sys_default');
```

### 4.2 数据增长计算

```
3年后数据量 = 初始数据量 × (1 + 月增长率)^月数
示例: 100GB × (1 + 0.05)^36 ≈ 100GB × 5.79 ≈ 579 GB

总存储需求 = 数据量 × 1.5（含索引+WAL+临时空间+备份）
示例: 579GB × 1.5 ≈ 869 GB
```

### 4.3 目录布局建议

| 目录 | 用途 | 大小规划 | IOPS要求 | 说明 |
|------|------|---------|---------|------|
| /opt/kingbase | 程序安装 | 20 GB | 低 | 二进制+配置 |
| /data/kingbase/data | 数据目录 | 3年数据×1.3 | 高 | 表数据+索引 |
| /data/kingbase/wal | WAL日志 | 数据量×0.2 | 极高 | 可独立分区或符号链接 |
| /data/kingbase/archive | WAL归档 | 数据量×0.5 | 中 | 归档日志 |
| /data/kingbase/backup | 备份 | 数据量×3 | 低 | 全量+增量备份 |
| /data/kingbase/temp | 临时空间 | 16-32 GB | 高 | 临时文件 |

## 五、WAL 空间估算

```sql
-- 查看WAL配置
SELECT name, setting, unit, context
FROM sys_settings
WHERE name IN ('wal_level', 'max_wal_size', 'min_wal_size',
               'wal_keep_size', 'checkpoint_timeout',
               'checkpoint_completion_target', 'archive_mode',
               'archive_command');

-- 查看WAL生成速率
SELECT wal_records,
       wal_fpi,
       wal_bytes,
       wal_buffers_full,
       wal_write,
       wal_sync,
       stats_reset
FROM sys_stat_wal;

-- 查看当前WAL文件数
SELECT count(*) AS wal_files,
       sys_size_pretty(sum(size)) AS total_wal_size
FROM sys_stat_file('sys_wal')
WHERE filename LIKE '%wal' OR filename LIKE '%history';
```

### WAL空间估算公式

```
日WAL生成量 ≈ 日写入数据量 × 1.5（含索引更新+回滚）
min_wal_size = 日WAL生成量 × 1（最小保留）
max_wal_size = 日WAL生成量 × 3（最大保留）
wal_keep_size = 复制延迟容忍量（备库恢复用）
```

## 六、连接数规划

```sql
-- 查看当前连接配置
SELECT name, setting, context
FROM sys_settings
WHERE name IN ('max_connections', 'superuser_reserved_connections');

-- 查看实际连接使用
SELECT count(*) AS total_connections,
       count(*) FILTER (WHERE state = 'active') AS active,
       count(*) FILTER (WHERE state = 'idle') AS idle,
       count(*) FILTER (WHERE state = 'idle in transaction') AS idle_in_txn,
       count(*) FILTER (WHERE backend_type = 'client backend') AS client_backends
FROM sys_stat_activity;
```

### 连接数规划建议

| 业务场景 | max_connections | 说明 |
|---------|----------------|------|
| 小型应用 | 100-200 | 连接池管理 |
| 中型应用 | 200-500 | 应用直连 |
| 大型应用 | 500-1000 | 需连接池中间件 |
| 读写分离 | 每节点200-300 | 分散连接 |

## 七、容量里程碑

| 里程碑 | 触发条件 | 动作建议 |
|--------|---------|---------|
| M1: 内存预警 | Buffer命中率<95% | 扩充内存或检查内存压力 |
| M2: CPU预警 | CPU利用率持续>70% | 扩展CPU核数 |
| M3: 存储预警 | 磁盘使用率>75% | 扩容磁盘/数据归档 |
| M4: 连接预警 | 连接数>max_connections×70% | 调整连接池/扩实例 |
| M5: WAL预警 | WAL堆积>max_wal_size×80% | 检查归档/检查点频率 |
| M6: 扩容节点 | 数据量增长超50% | 增加备副本/分库 |
