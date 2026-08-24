---
name: "db-oceanbase-monitor-anomaly-mysql"
description: "OceanBase MySQL 租户异常检测技能。核心能力：10 维度异常检测（会话异常、SQL 性能异常、资源异常、锁异常、连接异常、MemStore 异常、等待事件异常、事务异常、节点异常、副本异常），对照基线表分级评估（ok/warning/critical），输出结构化异常检测报告。适用场景：MySQL 租户下的异常排查、周期性异常检测、突发问题定位、健康度趋势分析。功能限制：本技能仅做只读查询与报告，不执行任何写操作、不修改配置参数、不终止会话。"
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
    desc: "指定租户名（可选，不填则检测所有 MySQL 租户）"
  - name: "lookback_minutes"
    type: "number"
    required: false
    default: 30
    desc: "回溯时间窗口（分钟，用于检测近期异常，默认 30 分钟）"
  - name: "anomaly_type"
    type: "string"
    required: false
    default: ""
    desc: "异常类型：session/sql/resource/lock/connection/memstore/waitevent/transaction/node/replica（可选，为空则全量检测）"
support_db: oceanbase-4.x-mysql
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-19"
---

# OceanBase MySQL 租户异常检测

本技能为只读异常检测技能，基于 `oceanbase.GV$OB_*` / `oceanbase.CDB_OB_*` 系列系统视图，对 OceanBase MySQL 租户进行 10 维度异常检测，对照基线表分级评估（ok/warning/critical），输出结构化异常检测报告。仅适用于 MySQL 租户模式。

---

## 核心能力
- 会话异常：活跃会话数激增、会话堆积、长时阻塞会话检测
- SQL 性能异常：SQL RT 突增、慢查询暴增、执行计划异常
- 资源异常：CPU/内存/磁盘使用率突增、资源逼近上限
- 锁异常：锁等待数激增、行锁冲突、锁等待超时
- 连接异常：连接数骤增、连接池耗尽风险
- MemStore 异常：MemStore 使用率过高、转储触发风险
- 等待事件异常：异常等待事件累积、IO/RPC 等待聚集
- 事务异常：长事务未提交、事务持续时间超阈值
- 节点异常：OBServer 节点异常下线、时钟偏差
- 副本异常：副本状态异常、缺少备副本

## 适用场景
- 周期性异常检测与健康度评估
- 突发性能问题快速定位异常维度
- 容量预警与资源瓶颈检测
- 异常根因分析辅助（提供异常维度线索）

## 功能限制 / 安全边界
- 不执行任何写操作（INSERT/UPDATE/DELETE/DDL）
- 不修改配置参数（不执行 `ALTER SYSTEM SET`）
- 不执行自动修复脚本
- 不终止会话（不执行 `KILL`）
- 不调用其它 Skill、不自动修复、仅按需手动触发
- 自包含、单一职责
- 仅适用于 MySQL 租户模式，Oracle 租户请使用 `db-oceanbase-monitor-anomaly-oracle`

---

## 一、推理框架：异常检测链

```
用户请求执行 OceanBase MySQL 租户异常检测
    |
    v
[1] 连接确认
    | 连接目标实例 → 确认租户范围（指定租户 / 所有 MySQL 租户）
    v
[2] 会话异常检测
    | 活跃会话数、阻塞会话、会话堆积趋势
    v
[3] SQL 性能异常检测
    | SQL RT 异常增长、慢查询暴增、执行计划退化
    v
[4] 资源异常检测
    | CPU/内存/磁盘使用率、资源分配饱和度
    v
[5] 锁异常检测
    | 锁等待数、锁等待时长、行锁冲突
    v
[6] 连接异常检测
    | 连接数骤增、连接使用率逼近上限
    v
[7] MemStore 异常检测
    | MemStore 使用率、冻结触发风险
    v
[8] 等待事件异常检测
    | 等待事件计数、TOP 等待事件分布
    v
[9] 事务异常检测
    | 长事务检测、事务持续时间
    v
[10] 节点异常检测
    | 节点状态、时钟偏差、可用性
    v
[11] 副本异常检测
    | 副本状态异常、副本数不足
    v
[12] 逐项对照基线评估 → 生成异常检测报告
```

---

## 二、核心检测视图

| 视图 | 用途 | 说明 |
|------|------|------|
| `oceanbase.GV$OB_PROCESSLIST` | 会话列表 | 活跃会话、阻塞会话、长事务 |
| `oceanbase.GV$OB_SQL_AUDIT` | SQL 审计 | 慢查询、SQL RT 异常 |
| `oceanbase.GV$OB_SERVERS` | 集群节点 | 节点状态、CPU/内存/磁盘 |
| `oceanbase.GV$OB_UNITS` | 资源单元 | 租户资源分配 |
| `oceanbase.GV$OB_TENANTS` | 租户信息 | 租户名、状态 |
| `oceanbase.GV$OB_MEMSTORE` | MemStore | 内存使用、冻结状态 |
| `oceanbase.GV$OB_PLAN_CACHE_STAT` | Plan Cache | 计划缓存命中率 |
| `oceanbase.GV$OB_SYSSTAT` | 系统统计 | 累积指标 |
| `oceanbase.GV$OB_SYS_EVENT_HISTORY` | 等待事件历史 | 等待事件统计 |
| `oceanbase.CDB_OB_TABLE_LOCATIONS` | 副本位置 | 副本状态与分布 |
| `oceanbase.GV$OB_TRANSACTION_PARTICIPANTS` | 事务参与者 | 活跃事务详情 |

---

## 三、异常检测 SQL

### 3.1 会话异常检测

#### 3.1.1 活跃会话数异常（当前）

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS active_sessions,
    COUNT(DISTINCT p.USER) AS active_users,
    COUNT(CASE WHEN p.TIME > 0 THEN 1 END) AS long_running_sessions,
    ROUND(MAX(p.TIME), 0) AS max_running_sec
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE p.STATE = 'ACTIVE'
  AND t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME
ORDER BY active_sessions DESC;
```

#### 3.1.2 阻塞会话检测

```sql
SELECT
    t.TENANT_NAME,
    p.ID AS session_id,
    p.USER,
    p.HOST,
    p.DB,
    p.COMMAND,
    p.TIME AS running_sec,
    p.STATE,
    LEFT(p.INFO, 200) AS sql_text
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE p.STATE = 'ACTIVE'
  AND t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND p.TIME > 60
ORDER BY p.TIME DESC
LIMIT 50;
```

### 3.2 SQL 性能异常检测

#### 3.2.1 慢查询暴增检测（回溯窗口内）

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS slow_query_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(MAX(ELAPSED_TIME) / 1000000, 3) AS max_elapsed_sec,
    ROUND(SUM(CASE WHEN ELAPSED_TIME > 10000000 THEN 1 ELSE 0 END) / COUNT(*) * 100, 1) AS extreme_slow_pct,
    COUNT(DISTINCT SQL_ID) AS distinct_slow_sql_count
FROM oceanbase.GV$OB_SQL_AUDIT sa
JOIN oceanbase.GV$OB_TENANTS t ON sa.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND REQUEST_TIME > DATE_SUB(NOW(), INTERVAL 30 MINUTE)
  AND ELAPSED_TIME > 1000000
  AND IS_INNER_SQL = 0
GROUP BY t.TENANT_NAME
ORDER BY slow_query_count DESC;
```

#### 3.2.2 SQL RT 异常突增（对比历史均值）

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS total_sql_count,
    ROUND(AVG(ELAPSED_TIME) / 1000, 2) AS avg_rt_ms,
    ROUND(PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY ELAPSED_TIME) / 1000, 2) AS p95_rt_ms,
    ROUND(PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY ELAPSED_TIME) / 1000, 2) AS p99_rt_ms,
    ROUND(MAX(ELAPSED_TIME) / 1000, 2) AS max_rt_ms
FROM oceanbase.GV$OB_SQL_AUDIT sa
JOIN oceanbase.GV$OB_TENANTS t ON sa.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND REQUEST_TIME > DATE_SUB(NOW(), INTERVAL 30 MINUTE)
  AND IS_INNER_SQL = 0
GROUP BY t.TENANT_NAME
ORDER BY avg_rt_ms DESC;
```

#### 3.2.3 TOP 慢 SQL 详情

```sql
SELECT
    t.TENANT_NAME,
    sa.SQL_ID,
    LEFT(sa.QUERY_SQL, 300) AS sql_text,
    COUNT(*) AS exec_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(MAX(ELAPSED_TIME) / 1000000, 3) AS max_elapsed_sec,
    ROUND(SUM(ELAPSED_TIME) / 1000000, 3) AS total_elapsed_sec
FROM oceanbase.GV$OB_SQL_AUDIT sa
JOIN oceanbase.GV$OB_TENANTS t ON sa.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND REQUEST_TIME > DATE_SUB(NOW(), INTERVAL 30 MINUTE)
  AND ELAPSED_TIME > 1000000
  AND IS_INNER_SQL = 0
GROUP BY t.TENANT_NAME, sa.SQL_ID, sa.QUERY_SQL
ORDER BY total_elapsed_sec DESC
LIMIT 20;
```

### 3.3 资源异常检测

#### 3.3.1 节点资源使用饱和度

```sql
SELECT
    SVR_IP,
    SVR_PORT,
    ZONE,
    STATUS,
    START_SERVICE_TIME,
    ROUND(CPU_ASSIGNED / NULLIF(CPU_CAPACITY, 0) * 100, 1) AS cpu_usage_pct,
    ROUND(MEM_ASSIGNED / NULLIF(MEM_CAPACITY, 0) * 100, 1) AS mem_usage_pct,
    ROUND(DATA_DISK_IN_USE / NULLIF(DATA_DISK_CAPACITY, 0) * 100, 1) AS disk_usage_pct,
    ROUND(MEM_CAPACITY / 1024 / 1024 / 1024, 2) AS mem_total_gb,
    ROUND((MEM_CAPACITY - MEM_ASSIGNED) / 1024 / 1024 / 1024, 2) AS mem_free_gb,
    ROUND(DATA_DISK_CAPACITY / 1024 / 1024 / 1024, 2) AS disk_total_gb,
    ROUND((DATA_DISK_CAPACITY - DATA_DISK_IN_USE) / 1024 / 1024 / 1024, 2) AS disk_free_gb
FROM oceanbase.GV$OB_SERVERS
ORDER BY ZONE, SVR_IP;
```

#### 3.3.2 租户资源分配饱和度

```sql
SELECT
    t.TENANT_NAME,
    u.SVR_IP,
    u.ZONE,
    ROUND(u.MAX_CPU, 2) AS max_cpu,
    ROUND(u.MIN_CPU, 2) AS min_cpu,
    ROUND(u.MAX_MEMORY / 1024 / 1024 / 1024, 2) AS max_memory_gb,
    ROUND(u.MAX_DISK_SIZE / 1024 / 1024 / 1024, 2) AS max_disk_gb
FROM oceanbase.GV$OB_UNITS u
JOIN oceanbase.GV$OB_TENANTS t ON u.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
ORDER BY t.TENANT_NAME, u.ZONE;
```

### 3.4 锁异常检测

#### 3.4.1 锁等待统计

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS lock_wait_count,
    ROUND(MAX(WAIT_TIME_MICRO) / 1000000, 3) AS max_wait_sec,
    ROUND(AVG(WAIT_TIME_MICRO) / 1000000, 3) AS avg_wait_sec
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND p.STATE = 'ACTIVE'
  AND p.INFO IS NOT NULL
  AND (UPPER(p.INFO) LIKE '%LOCK%' OR UPPER(p.INFO) LIKE '%WAIT%')
GROUP BY t.TENANT_NAME
ORDER BY lock_wait_count DESC;
```

#### 3.4.2 锁等待详情

```sql
SELECT
    t.TENANT_NAME,
    p.ID AS session_id,
    p.USER,
    p.HOST,
    p.TIME AS running_sec,
    p.WAIT_TIME_MICRO,
    LEFT(p.INFO, 300) AS sql_text
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND p.STATE = 'ACTIVE'
  AND p.INFO IS NOT NULL
  AND (UPPER(p.INFO) LIKE '%LOCK%' OR UPPER(p.INFO) LIKE '%WAIT%')
ORDER BY p.WAIT_TIME_MICRO DESC
LIMIT 30;
```

### 3.5 连接异常检测

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS current_conn,
    COUNT(CASE WHEN p.STATE = 'ACTIVE' THEN 1 END) AS active_conn,
    COUNT(CASE WHEN p.STATE = 'SLEEP' THEN 1 END) AS idle_conn,
    MAX(t.MAX_CONNECTION_LIMIT) AS max_conn,
    ROUND(COUNT(*) / NULLIF(MAX(t.MAX_CONNECTION_LIMIT), 0) * 100, 1) AS usage_pct,
    CASE
        WHEN ROUND(COUNT(*) / NULLIF(MAX(t.MAX_CONNECTION_LIMIT), 0) * 100, 1) > 85 THEN 'critical'
        WHEN ROUND(COUNT(*) / NULLIF(MAX(t.MAX_CONNECTION_LIMIT), 0) * 100, 1) > 70 THEN 'warning'
        ELSE 'ok'
    END AS conn_status
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME, t.TENANT_ID
ORDER BY usage_pct DESC;
```

### 3.6 MemStore 异常检测

```sql
SELECT
    t.TENANT_NAME,
    SUM(TOTAL) AS total_memstore,
    SUM(USED) AS used_memstore,
    ROUND(SUM(USED) / NULLIF(SUM(TOTAL), 0) * 100, 2) AS memstore_usage_pct,
    SUM(FREEZE_TRIGGER) AS freeze_trigger,
    ROUND(SUM(USED) / NULLIF(SUM(FREEZE_TRIGGER), 0) * 100, 2) AS freeze_trigger_pct,
    CASE
        WHEN ROUND(SUM(USED) / NULLIF(SUM(TOTAL), 0) * 100, 2) > 85 THEN 'critical'
        WHEN ROUND(SUM(USED) / NULLIF(SUM(TOTAL), 0) * 100, 2) > 70 THEN 'warning'
        ELSE 'ok'
    END AS memstore_status
FROM oceanbase.GV$OB_MEMSTORE ms
JOIN oceanbase.GV$OB_TENANTS t ON ms.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME
ORDER BY memstore_usage_pct DESC;
```

### 3.7 等待事件异常检测

```sql
SELECT
    t.TENANT_NAME,
    eh.EVENT,
    COUNT(*) AS wait_count,
    ROUND(SUM(eh.TOTAL_WAITS), 0) AS total_waits,
    ROUND(AVG(eh.TIME_WAITED_MICRO) / 1000, 2) AS avg_wait_ms,
    ROUND(SUM(eh.TIME_WAITED_MICRO) / 1000, 2) AS total_wait_ms
FROM oceanbase.GV$OB_SYS_EVENT_HISTORY eh
JOIN oceanbase.GV$OB_TENANTS t ON eh.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND eh.TIME_WAITED_MICRO > 0
GROUP BY t.TENANT_NAME, eh.EVENT
ORDER BY total_wait_ms DESC
LIMIT 50;
```

### 3.8 事务异常检测

#### 3.8.1 长事务统计

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS long_trx_count,
    ROUND(MAX(TIMESTAMPDIFF(SECOND, p.TIME, NOW())), 0) AS max_trx_duration_sec,
    ROUND(AVG(TIMESTAMPDIFF(SECOND, p.TIME, NOW())), 0) AS avg_trx_duration_sec
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND p.STATE = 'ACTIVE'
  AND TIMESTAMPDIFF(SECOND, p.TIME, NOW()) > 60
GROUP BY t.TENANT_NAME
ORDER BY long_trx_count DESC;
```

#### 3.8.2 长事务详情

```sql
SELECT
    t.TENANT_NAME,
    p.ID AS session_id,
    p.USER,
    p.HOST,
    p.DB,
    TIMESTAMPDIFF(SECOND, p.TIME, NOW()) AS trx_duration_sec,
    LEFT(p.INFO, 300) AS sql_text
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND p.STATE = 'ACTIVE'
  AND TIMESTAMPDIFF(SECOND, p.TIME, NOW()) > 60
ORDER BY trx_duration_sec DESC
LIMIT 30;
```

### 3.9 节点异常检测

```sql
SELECT
    SVR_IP,
    SVR_PORT,
    ZONE,
    STATUS,
    START_SERVICE_TIME,
    BUILD_VERSION,
    ROUND((CPU_CAPACITY - CPU_ASSIGNED) / NULLIF(CPU_CAPACITY, 0) * 100, 1) AS cpu_free_pct,
    ROUND((MEM_CAPACITY - MEM_ASSIGNED) / NULLIF(MEM_CAPACITY, 0) * 100, 1) AS mem_free_pct,
    CASE
        WHEN STATUS != 'ACTIVE' THEN 'critical'
        WHEN ROUND((CPU_CAPACITY - CPU_ASSIGNED) / NULLIF(CPU_CAPACITY, 0) * 100, 1) < 10 THEN 'warning'
        WHEN ROUND((MEM_CAPACITY - MEM_ASSIGNED) / NULLIF(MEM_CAPACITY, 0) * 100, 1) < 10 THEN 'warning'
        ELSE 'ok'
    END AS node_status
FROM oceanbase.GV$OB_SERVERS
ORDER BY ZONE, SVR_IP;
```

### 3.10 副本异常检测

```sql
SELECT
    t.TENANT_NAME,
    REPLICA_STATUS,
    ROLE,
    COUNT(*) AS replica_count
FROM oceanbase.CDB_OB_TABLE_LOCATIONS tl
JOIN oceanbase.GV$OB_TENANTS t ON tl.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND REPLICA_STATUS != 'NORMAL'
GROUP BY t.TENANT_NAME, REPLICA_STATUS, ROLE
ORDER BY replica_count DESC;
```

---

## 四、异常检测基线表

| 检测维度 | 检测项 | 正常范围 | 警告阈值 | 严重阈值 | 评估方向 |
|---------|--------|---------|---------|---------|---------|
| 会话异常 | 活跃会话数 | < 50 | 50 ~ 100 | > 100 | 越高越危险 |
| 会话异常 | 阻塞会话数 | 0 | 1 ~ 5 | > 5 | 越高越危险 |
| 会话异常 | 会话最大运行时长 | < 60s | 60s ~ 300s | > 300s | 越久越危险 |
| SQL 性能 | 慢查询数(30min) | < 10 | 10 ~ 50 | > 50 | 越高越危险 |
| SQL 性能 | SQL 平均 RT | < 10ms | 10ms ~ 100ms | > 100ms | 越高越危险 |
| SQL 性能 | P99 RT | < 100ms | 100ms ~ 500ms | > 500ms | 越高越危险 |
| SQL 性能 | 极端慢 SQL 占比 | < 1% | 1% ~ 5% | > 5% | 越高越危险 |
| 资源异常 | CPU 使用率 | < 70% | 70% ~ 90% | > 90% | 越高越危险 |
| 资源异常 | 内存使用率 | < 70% | 70% ~ 85% | > 85% | 越高越危险 |
| 资源异常 | 磁盘使用率 | < 70% | 70% ~ 85% | > 85% | 越高越危险 |
| 资源异常 | 资源剩余可用 | > 30% | 10% ~ 30% | < 10% | 越低越危险 |
| 锁异常 | 锁等待数 | 0 | 1 ~ 5 | > 5 | 越高越危险 |
| 锁异常 | 锁等待最大时长 | 0s | 10s ~ 60s | > 60s | 越久越危险 |
| 连接异常 | 连接使用率 | < 70% | 70% ~ 85% | > 85% | 越高越危险 |
| 连接异常 | 空闲连接占比 | > 50% | 20% ~ 50% | < 20% | 越低越危险 |
| MemStore | MemStore 使用率 | < 70% | 70% ~ 85% | > 85% | 越高越危险 |
| MemStore | 冻结触发百分比 | < 70% | 70% ~ 90% | > 90% | 越高越危险 |
| 等待事件 | 等待事件总耗时 | < 1s | 1s ~ 10s | > 10s | 越久越危险 |
| 等待事件 | 单事件平均等待 | < 10ms | 10ms ~ 50ms | > 50ms | 越高越危险 |
| 事务异常 | 长事务数(>60s) | 0 | 1 ~ 3 | > 3 | 越高越危险 |
| 事务异常 | 事务最大持续时间 | < 60s | 60s ~ 300s | > 300s | 越久越危险 |
| 节点异常 | 节点在线状态 | 全部 ACTIVE | 有非 ACTIVE | 节点异常下线 | 状态异常 |
| 节点异常 | CPU 剩余可用 | > 30% | 10% ~ 30% | < 10% | 越低越危险 |
| 节点异常 | 内存剩余可用 | > 30% | 10% ~ 30% | < 10% | 越低越危险 |
| 副本异常 | 副本状态异常数 | 0 | 1 ~ 5 | > 5 | 越高越危险 |

---

## 五、报告输出模板

```text
# OceanBase MySQL 租户异常检测报告
> 实例: {instance_host} | 时间: {timestamp}
> 租户范围: {tenant_name 或 "所有 MySQL 租户"}
> 回溯窗口: {lookback_minutes} 分钟
> 概览: 共检测 10 维度 24 项 | 严重 X 项 | 警告 Y 项 | 正常 Z 项

## 异常总览

| 异常维度 | 租户 | 检测项 | 当前值 | 严重程度 | 阈值 |
|---------|------|--------|--------|---------|------|
| 会话异常 | mysql_01 | 活跃会话数 | 120 | critical | 严重>100 |
| SQL 性能 | mysql_01 | 慢查询数(30min) | 60 | critical | 严重>50 |
| 连接异常 | mysql_02 | 连接使用率 | 88% | critical | 严重>85% |

## 各维度异常详情

### 1. 会话异常
| 租户 | 活跃会话 | 阻塞会话 | 最长运行(s) | 状态 |
|------|---------|---------|------------|------|
| {tenant_name} | 23 | 0 | 15 | ok |

### 2. SQL 性能异常
| 租户 | 慢查询数 | 平均 RT(ms) | P99 RT(ms) | 极端慢SQL% | 状态 |
|------|---------|------------|-----------|-----------|------|
| {tenant_name} | 5 | 8.2 | 120 | 0.5 | ok |

### 3. 资源异常
| 节点 IP | Zone | CPU 使用率 | 内存使用率 | 磁盘使用率 | 状态 |
|---------|------|-----------|-----------|-----------|------|
| 10.0.0.1 | zone1 | 65% | 72% | 45% | warning |

### 4. 锁异常
| 租户 | 锁等待数 | 最大等待(s) | 平均等待(s) | 状态 |
|------|---------|------------|------------|------|
| {tenant_name} | 0 | 0 | 0 | ok |

### 5. 连接异常
| 租户 | 当前连接 | 最大连接 | 使用率 | 活跃连接 | 空闲连接 | 状态 |
|------|---------|---------|--------|---------|---------|------|
| {tenant_name} | 45 | 100 | 45% | 12 | 33 | ok |

### 6. MemStore 异常
| 租户 | MemStore 使用率 | 冻结触发% | 状态 |
|------|----------------|----------|------|
| {tenant_name} | 65% | 72% | ok |

### 7. 等待事件异常
| 租户 | TOP 等待事件 | 等待次数 | 总耗时(ms) | 平均耗时(ms) |
|------|------------|---------|-----------|------------|
| {tenant_name} | db file sequential read | 5000 | 2500 | 0.5 |

### 8. 事务异常
| 租户 | 长事务数 | 最大持续时间(s) | 平均持续时间(s) | 状态 |
|------|---------|---------------|---------------|------|
| {tenant_name} | 0 | 0 | 0 | ok |

### 9. 节点异常
| 节点 IP | Zone | 状态 | CPU 剩余 | 内存剩余 | 风险 |
|---------|------|------|---------|---------|------|
| 10.0.0.1 | zone1 | ACTIVE | 35% | 28% | ok |

### 10. 副本异常
| 租户 | 异常状态 | 角色 | 异常副本数 |
|------|---------|------|----------|
| {tenant_name} | - | - | 0 |

## 建议
- **critical 项**：列出当前值与严重阈值，需立即排查处理
- **warning 项**：列出当前值与警告阈值，建议持续关注
- 会话异常详情：列出阻塞会话 ID、用户、SQL 文本
- SQL 性能异常详情：列出 TOP 慢 SQL 的 SQL_ID、执行次数、平均耗时
- 锁等待详情：列出锁等待会话 ID、等待时长、SQL 文本
- 长事务详情：列出长事务会话 ID、持续时间、SQL 文本
```

---

## 六、异常处理
- 单条检测 SQL 失败不影响整体，该维度标记 `unknown` 后继续其余检测。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 视图不存在时，提示确认版本兼容性（需 OceanBase 4.x MySQL 租户）。
- 租户不存在或无数据时，提示检查租户名或范围。
- 本技能仅做只读查询，不执行任何 DDL/DML，单次执行耗时 ≤10s，无第三方依赖、无常驻逻辑。

## 七、输出格式
- 结构化输出异常检测报告，包含：
  - 异常总览表（所有 critical/warning 项一目了然）
  - 各维度异常详情表（含当前值、状态、基线）
  - critical 项详情（阻塞会话、TOP 慢 SQL、锁等待、长事务等）
  - 优化建议（参考，不执行）
- 标注租户模式为 MySQL 租户、回溯窗口及检测时间
- 支持 Markdown / HTML 两种格式输出