---
name: "db-oceanbase-monitor-realtime-mysql"
description: "OceanBase MySQL 租户实时指标监控技能。核心能力：采集 QPS、TPS、SQL RT、活跃会话、CPU/内存/磁盘使用率、IOPS、Plan Cache 命中率、连接使用率、MemStore 使用率、RPC 流量、等待事件等 12 项实时性能指标，支持快照间隔计算速率类指标，对照基线表分级评估（ok/warning/critical），输出结构化实时监控报告。适用场景：MySQL 租户下的实时性能监控、压测期间指标观测、异常排查时的实时指标快照、资源使用率趋势分析。功能限制：本技能仅做只读查询与报告，不执行任何写操作、不修改配置参数、不终止会话。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "OceanBase 实例地址（host:port）"
  - name: "tenant_name"
    type: "string"
    required: false
    default: ""
    desc: "指定租户名（可选，不填则监控所有 MySQL 租户）"
  - name: "snapshot_interval"
    type: "number"
    required: false
    default: 5
    desc: "快照间隔秒数（用于计算 QPS/TPS/IOPS 等速率指标，默认 5s）"
  - name: "metric_type"
    type: "string"
    required: false
    default: ""
    desc: "指标类型：qps/tps/rt/session/resource/cache/iops（可选，为空则全量采集）"
support_db: oceanbase-4.x-mysql
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-19"
---

# OceanBase MySQL 租户实时指标监控

本技能为只读实时指标采集技能，基于 `oceanbase.GV$OB_*` / `oceanbase.CDB_OB_*` 系列系统视图，对 OceanBase MySQL 租户进行多维度实时性能指标采集，通过两次快照差值计算速率类指标（QPS/TPS/IOPS），对照基线表分级评估（ok/warning/critical），输出结构化实时监控报告。仅适用于 MySQL 租户模式。

---

## 核心能力
- QPS：每秒查询数（基于 `sql_select_count` / `sql_insert_count` / `sql_replace_count` / `sql_update_count` / `sql_delete_count` 两次快照差值计算）
- TPS：每秒事务数（基于 `trans_count` 两次快照差值计算）
- SQL RT：最近时段的 SQL 平均响应时间和最大响应时间
- 活跃会话：各租户当前活跃会话数
- CPU 使用率：节点 CPU 使用率及租户 CPU 分配
- 内存使用率：租户内存分配与 MemStore 使用率
- 磁盘使用率：租户磁盘分配与使用
- IOPS：每秒 IO 读写次数（基于 `io_read_count` / `io_write_count` 两次快照差值计算）
- Plan Cache 命中率：执行计划缓存命中率
- 连接使用率：当前连接数、最大连接数及使用率
- MemStore 使用率：冻结/活跃 MemStore 内存使用占比
- RPC 流量：每秒 RPC 收发包量及字节数（基于 `rpc_packet_in` / `rpc_packet_out` 两次快照差值计算）

## 适用场景
- 实时性能监控与资源使用率检查
- 压测期间性能指标实时观测
- 异常排查时的实时指标快照采集
- 资源使用率趋势分析

## 功能限制 / 安全边界
- 不执行任何写操作（INSERT/UPDATE/DELETE/DDL）
- 不修改配置参数（不执行 `ALTER SYSTEM SET`）
- 不执行自动修复脚本
- 不终止会话（不执行 `KILL`）
- 不调用其它 Skill、不自动修复、仅按需手动触发
- 自包含、单一职责
- 仅适用于 MySQL 租户模式，Oracle 租户请使用 `db-oceanbase-monitor-realtime-oracle`

---

## 一、推理框架：实时指标采集链

```
用户请求执行 OceanBase MySQL 租户实时指标采集
    |
    v
[1] 连接确认
    | 连接目标实例 → 确认租户范围（指定租户 / 所有 MySQL 租户）
    v
[2] 第一轮快照采集（速率类指标基线）
    | QPS 相关 SQL 操作计数、TPS 事务计数、IO 读写计数、RPC 统计
    v
[3] 等待 snapshot_interval 秒
    v
[4] 第二轮快照采集（速率类指标末值）
    | 同 [2] 的 SQL 再次执行
    v
[5] 即时指标采集
    | 活跃会话、SQL RT、CPU/内存/磁盘、连接数、MemStore、Plan Cache 命中率
    v
[6] 速率计算
    | QPS = (sql_count_t2 - sql_count_t1) / interval
    | TPS = (trans_count_t2 - trans_count_t1) / interval
    | IOPS = (io_count_t2 - io_count_t1) / interval
    | RPC = (rpc_count_t2 - rpc_count_t1) / interval
    v
[7] 逐项对照基线评估 → 生成实时监控报告
```

---

## 二、核心监控视图

| 视图 | 用途 | 说明 |
|------|------|------|
| `oceanbase.GV$OB_SYSSTAT` | 系统累积统计 | QPS/TPS/IOPS/PRC 速率计算源数据 |
| `oceanbase.GV$OB_PROCESSLIST` | 会话列表 | 活跃会话数、连接数 |
| `oceanbase.GV$OB_SQL_AUDIT` | SQL 审计 | 最近时段 SQL 响应时间 |
| `oceanbase.GV$OB_SERVERS` | 集群节点信息 | CPU、内存、磁盘资源使用 |
| `oceanbase.GV$OB_UNITS` | 租户资源单元 | 租户 CPU、内存、磁盘分配 |
| `oceanbase.GV$OB_TENANTS` | 租户信息 | 租户名、状态、创建时间 |
| `oceanbase.GV$OB_MEMSTORE` | MemStore | 冻结/活跃内存使用 |
| `oceanbase.GV$OB_PLAN_CACHE_STAT` | Plan Cache | 执行计划缓存命中率 |

---

## 三、实时指标采集 SQL

### 3.1 第一轮快照 —— 速率类指标基线（需执行两次，间隔 snapshot_interval 秒）

```sql
-- 快照 1：SQL 操作计数（QPS 计算源）
SELECT t.TENANT_NAME,
       SUM(CASE WHEN s.STAT_NAME = 'sql_select_count'  THEN s.VALUE ELSE 0 END) AS sql_select,
       SUM(CASE WHEN s.STAT_NAME = 'sql_insert_count'  THEN s.VALUE ELSE 0 END) AS sql_insert,
       SUM(CASE WHEN s.STAT_NAME = 'sql_replace_count' THEN s.VALUE ELSE 0 END) AS sql_replace,
       SUM(CASE WHEN s.STAT_NAME = 'sql_update_count'  THEN s.VALUE ELSE 0 END) AS sql_update,
       SUM(CASE WHEN s.STAT_NAME = 'sql_delete_count'  THEN s.VALUE ELSE 0 END) AS sql_delete,
       SUM(CASE WHEN s.STAT_NAME = 'trans_count'       THEN s.VALUE ELSE 0 END) AS trans_count,
       SUM(CASE WHEN s.STAT_NAME = 'io_read_count'     THEN s.VALUE ELSE 0 END) AS io_read_count,
       SUM(CASE WHEN s.STAT_NAME = 'io_write_count'    THEN s.VALUE ELSE 0 END) AS io_write_count,
       SUM(CASE WHEN s.STAT_NAME = 'rpc_packet_in'     THEN s.VALUE ELSE 0 END) AS rpc_packet_in,
       SUM(CASE WHEN s.STAT_NAME = 'rpc_packet_out'    THEN s.VALUE ELSE 0 END) AS rpc_packet_out
FROM oceanbase.GV$OB_SYSSTAT s
JOIN oceanbase.GV$OB_TENANTS t ON s.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND s.STAT_NAME IN ('sql_select_count', 'sql_insert_count', 'sql_replace_count',
                       'sql_update_count', 'sql_delete_count', 'trans_count',
                       'io_read_count', 'io_write_count',
                       'rpc_packet_in', 'rpc_packet_out')
GROUP BY t.TENANT_NAME
ORDER BY t.TENANT_NAME;
```

> 快照采集后等待 `snapshot_interval` 秒，再执行相同 SQL 获取第二轮快照。
> 速率计算公式：`指标速率 = (snapshot2.VALUE - snapshot1.VALUE) / snapshot_interval`

### 3.2 活跃会话数

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS active_sessions,
    COUNT(DISTINCT USER) AS active_users
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE p.STATE = 'ACTIVE'
  AND t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME
ORDER BY active_sessions DESC;
```

### 3.3 SQL 响应时间（最近 5 分钟）

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS sql_count,
    ROUND(AVG(ELAPSED_TIME) / 1000, 2) AS avg_rt_ms,
    ROUND(MAX(ELAPSED_TIME) / 1000, 2) AS max_rt_ms,
    ROUND(MIN(ELAPSED_TIME) / 1000, 2) AS min_rt_ms,
    ROUND(SUM(CASE WHEN ELAPSED_TIME > 1000000 THEN 1 ELSE 0 END) / COUNT(*) * 100, 1) AS slow_sql_pct
FROM oceanbase.GV$OB_SQL_AUDIT sa
JOIN oceanbase.GV$OB_TENANTS t ON sa.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND REQUEST_TIME > DATE_SUB(NOW(), INTERVAL 5 MINUTE)
  AND IS_INNER_SQL = 0
GROUP BY t.TENANT_NAME
ORDER BY avg_rt_ms DESC;
```

### 3.4 连接使用率

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS current_conn,
    COUNT(CASE WHEN p.STATE = 'ACTIVE' THEN 1 END) AS active_conn,
    COUNT(CASE WHEN p.STATE = 'SLEEP' THEN 1 END) AS idle_conn,
    MAX(t.MAX_CONNECTION_LIMIT) AS max_conn,
    ROUND(COUNT(*) / NULLIF(MAX(t.MAX_CONNECTION_LIMIT), 0) * 100, 1) AS usage_pct
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME
ORDER BY usage_pct DESC;
```

### 3.5 MemStore 使用率

```sql
SELECT
    t.TENANT_NAME,
    SUM(TOTAL) AS total_memstore,
    SUM(USED) AS used_memstore,
    ROUND(SUM(USED) / NULLIF(SUM(TOTAL), 0) * 100, 2) AS memstore_usage_pct,
    SUM(FREEZE_TRIGGER) AS freeze_trigger,
    ROUND(SUM(USED) / NULLIF(SUM(FREEZE_TRIGGER), 0) * 100, 2) AS freeze_trigger_pct
FROM oceanbase.GV$OB_MEMSTORE ms
JOIN oceanbase.GV$OB_TENANTS t ON ms.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME
ORDER BY memstore_usage_pct DESC;
```

### 3.6 Plan Cache 命中率

```sql
SELECT
    t.TENANT_NAME,
    SUM(HIT_COUNT) AS total_hits,
    SUM(MISS_COUNT) AS total_misses,
    SUM(HIT_COUNT + MISS_COUNT) AS total_accesses,
    ROUND(SUM(HIT_COUNT) / NULLIF(SUM(HIT_COUNT + MISS_COUNT), 0) * 100, 2) AS plan_cache_hit_ratio_pct
FROM oceanbase.GV$OB_PLAN_CACHE_STAT pcs
JOIN oceanbase.GV$OB_TENANTS t ON pcs.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME
ORDER BY plan_cache_hit_ratio_pct ASC;
```

### 3.7 节点资源使用

```sql
SELECT
    SVR_IP,
    SVR_PORT,
    ZONE,
    STATUS,
    ROUND(CPU_CAPACITY, 2) AS cpu_capacity,
    ROUND(CPU_CAPACITY_MAX, 2) AS cpu_max,
    ROUND(CPU_ASSIGNED, 2) AS cpu_assigned,
    ROUND(CPU_ASSIGNED / NULLIF(CPU_CAPACITY, 0) * 100, 1) AS cpu_assign_pct,
    ROUND(MEM_CAPACITY / 1024 / 1024 / 1024, 2) AS mem_total_gb,
    ROUND(MEM_ASSIGNED / 1024 / 1024 / 1024, 2) AS mem_assigned_gb,
    ROUND(MEM_ASSIGNED / NULLIF(MEM_CAPACITY, 0) * 100, 1) AS mem_assign_pct,
    ROUND(MEM_CAPACITY - MEM_ASSIGNED, 0) / 1024 / 1024 / 1024 AS mem_free_gb,
    ROUND(DATA_DISK_CAPACITY / 1024 / 1024 / 1024, 2) AS disk_total_gb,
    ROUND(DATA_DISK_IN_USE / 1024 / 1024 / 1024, 2) AS disk_used_gb,
    ROUND(DATA_DISK_IN_USE / NULLIF(DATA_DISK_CAPACITY, 0) * 100, 1) AS disk_usage_pct
FROM oceanbase.GV$OB_SERVERS
ORDER BY ZONE, SVR_IP;
```

### 3.8 租户资源分配

```sql
SELECT
    t.TENANT_NAME,
    u.SVR_IP,
    u.ZONE,
    ROUND(u.MAX_CPU, 2) AS max_cpu,
    ROUND(u.MIN_CPU, 2) AS min_cpu,
    ROUND(u.MAX_MEMORY / 1024 / 1024 / 1024, 2) AS max_memory_gb,
    ROUND(u.MIN_MEMORY / 1024 / 1024 / 1024, 2) AS min_memory_gb,
    ROUND(u.MAX_DISK_SIZE / 1024 / 1024 / 1024, 2) AS max_disk_gb
FROM oceanbase.GV$OB_UNITS u
JOIN oceanbase.GV$OB_TENANTS t ON u.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
ORDER BY t.TENANT_NAME, u.ZONE;
```

---

## 四、实时指标基线表

| 指标 | 正常范围 | 警告阈值 | 严重阈值 | 评估方向 |
|------|---------|---------|---------|---------|
| QPS 波动 | 稳态 ±20% | 波动 ±50% | 波动 > 100% | 异常波动越大越危险 |
| TPS 波动 | 稳态 ±20% | 波动 ±50% | 波动 > 100% | 异常波动越大越危险 |
| SQL 平均 RT | < 10ms | 10ms ~ 100ms | > 100ms | 越高越危险 |
| 慢 SQL 占比 | < 1% | 1% ~ 5% | > 5% | 越高越危险 |
| 活跃会话数 | < 50 | 50 ~ 100 | > 100 | 越高越危险 |
| 连接使用率 | < 70% | 70% ~ 85% | > 85% | 越高越危险 |
| CPU 分配率 | < 70% | 70% ~ 90% | > 90% | 越高越危险 |
| 内存分配率 | < 70% | 70% ~ 85% | > 85% | 越高越危险 |
| 磁盘使用率 | < 70% | 70% ~ 85% | > 85% | 越高越危险 |
| MemStore 使用率 | < 70% | 70% ~ 85% | > 85% | 越高越危险 |
| Plan Cache 命中率 | > 90% | 70% ~ 90% | < 70% | 越低越危险 |
| IOPS 读延迟 | < 10ms | 10ms ~ 50ms | > 50ms | 越高越危险 |

---

## 五、报告输出模板

```text
# OceanBase MySQL 租户实时指标报告
> 实例: {instance_host} | 时间: {timestamp}
> 租户范围: {tenant_name 或 "所有 MySQL 租户"}
> 快照间隔: {snapshot_interval}s
> 概览: 共检查 12 项 | 严重 X 项 | 警告 Y 项 | 正常 Z 项

## 速率类指标（{snapshot_interval}s 间隔差值）

| 租户 | QPS | TPS | 读 IOPS | 写 IOPS | RPC In/s | RPC Out/s |
|------|-----|-----|---------|---------|----------|-----------|
| {tenant_name} | 1234 | 56 | 200 | 150 | 5000 | 4800 |

## 节点资源概览

| 节点 IP | Zone | CPU 分配率 | 内存分配率 | 磁盘使用率 | 状态 |
|---------|------|-----------|-----------|-----------|------|
| 10.0.0.1 | zone1 | 45% | 60% | 35% | ACTIVE |

## 各租户实时指标详情

### 租户: {tenant_name}
| 指标 | 当前值 | 状态 | 基线 |
|------|--------|------|------|
| QPS | 1234 | ok | 正常波动 ±20% |
| TPS | 56 | ok | 正常波动 ±20% |
| SQL 平均 RT | 5.2ms | ok | 警告>10ms 严重>100ms |
| 慢 SQL 占比 | 0.3% | ok | 警告>1% 严重>5% |
| 活跃会话数 | 23 | ok | 警告>50 严重>100 |
| 连接使用率 | 45% | ok | 警告>70% 严重>85% |
| MemStore 使用率 | 65% | ok | 警告>70% 严重>85% |
| Plan Cache 命中率 | 95.2% | ok | 警告<90% 严重<70% |
| 读 IOPS | 200 | ok | 正常波动 ±50% |
| 写 IOPS | 150 | ok | 正常波动 ±50% |

## 建议
- **critical 项**：列出当前值与严重阈值，提示需立即处理
- **warning 项**：列出当前值与警告阈值，提示建议关注
- 活跃会话 Top SQL（如有）：列出 SQL 摘要、执行耗时、会话数
```

---

## 六、异常处理
- 单条采集 SQL 失败不影响整体，该维度标记 `unknown` 后继续其余采集。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 视图不存在时，提示确认版本兼容性（需 OceanBase 4.x MySQL 租户）。
- 租户不存在或无数据时，提示检查租户名或范围。
- 快照间隔内连接中断时，速率类指标统一标记为 `unknown`，即时类指标继续采集。
- 本技能仅做只读查询，不执行任何 DDL/DML，单次执行耗时 ≤10s（含快照间隔），无第三方依赖、无常驻逻辑。

## 七、输出格式
- 结构化输出实时监控报告，包含：
  - 速率类指标（QPS/TPS/IOPS/RPC）—— 基于两次快照差值
  - 节点资源概览（CPU/内存/磁盘）
  - 各租户实时指标详情表（含当前值、状态、基线）
  - 异常项汇总（critical / warning 分级）
  - 优化建议（参考，不执行）
- 标注租户模式为 MySQL 租户、快照间隔及采集时间
- 支持 Markdown / HTML 两种格式输出