---
name: "db-oceanbase-inspect-mysql"
description: "OceanBase MySQL 租户巡检技能。核心能力：12 维度健康指标采集（集群节点、租户资源、连接、副本、合并、备份、慢查询、锁等待、长事务、MemStore、Plan Cache、无主键表）并对照统一阈值表分级评估（ok/warning/critical），输出结构化巡检报告（Markdown/HTML）。适用场景：MySQL 租户下的实例健康巡检、交付前检查、周期性健康评估、异常项快速定位。功能限制：本技能仅做只读查询与报告，不执行任何写操作、不修改配置参数、不执行自动修复、不终止会话。"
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
    desc: "指定租户名（可选，不填则巡检所有 MySQL 租户）"
  - name: "report_format"
    type: "string"
    required: false
    default: "markdown"
    desc: "报告格式：markdown/html（可选）"
support_db: oceanbase-4.x-mysql
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-18"
---

# OceanBase MySQL 租户巡检

本技能为只读巡检技能，基于 `oceanbase.GV$OB_*` / `oceanbase.CDB_OB_*` 系列系统视图，对 OceanBase MySQL 租户进行多维度健康巡检，对照统一阈值表分级评估（ok/warning/critical），输出结构化巡检报告。仅适用于 MySQL 租户模式。

---

## 核心能力
- 集群节点状态：检查 OBServer 节点在线状态、版本信息
- 租户资源使用：CPU、内存、磁盘使用率及分配情况
- 连接使用率：当前连接数、最大连接数、连接使用率
- 副本状态：副本分布、副本状态（NORMAL/REPLICA_BUILDING 等）
- 合并状态：最近一次合并状态、合并耗时
- 备份状态：最近备份时间、备份状态（成功/失败）
- 慢查询统计：指定时间范围内慢查询数量
- 锁等待：当前锁等待数、锁等待时长
- 长事务：超过阈值的活跃事务
- MemStore 使用率：冻结/活跃 MemStore 内存使用
- Plan Cache 命中率：执行计划缓存命中率
- 无主键表：无主键用户表数量

## 适用场景
- 实例健康巡检与交付前检查
- 周期性健康评估与异常项快速定位
- 巡检报告自动生成（Markdown/HTML）
- 集群资源使用趋势分析

## 功能限制 / 安全边界
- 不执行任何写操作（INSERT/UPDATE/DELETE/DDL）
- 不修改配置参数（不执行 `ALTER SYSTEM SET`）
- 不执行自动修复脚本
- 不终止会话（不执行 `KILL`）
- 不调用其它 Skill、不自动修复、仅按需手动触发
- 自包含、单一职责
- 仅适用于 MySQL 租户模式，Oracle 租户请使用 `db-oceanbase-inspect-oracle`

---

## 一、推理框架：巡检诊断链

```
用户请求执行 OceanBase MySQL 租户巡检
    |
    v
[1] 连接确认
    | 连接目标实例 → 确认租户范围（指定租户 / 所有 MySQL 租户）
    v
[2] 集群节点状态
    | 检查 OBServer 节点在线状态、版本、启动时间
    v
[3] 租户资源使用
    | CPU、内存、磁盘使用率、资源分配规格
    v
[4] 连接与并发
    | 连接数使用率、活跃会话数
    v
[5] 副本状态
    | 副本分布、副本状态异常检查
    v
[6] 合并与转储
    | 最近合并状态、合并耗时、冻结次数
    v
[7] 备份状态
    | 最近备份时间、备份状态
    v
[8] 慢查询与锁等待
    | 慢查询数、锁等待数、长事务数
    v
[9] 内存与缓存
    | MemStore 使用率、Plan Cache 命中率
    v
[10] 对象健康
    | 无主键表、表碎片、索引状态
    v
[11] 逐项对照阈值评估 → 生成巡检报告
```

---

## 二、核心巡检视图

| 视图 | 用途 | 说明 |
|------|------|------|
| `oceanbase.GV$OB_SERVERS` | 集群节点信息 | 节点状态、版本、启动时间 |
| `oceanbase.GV$OB_UNITS` | 租户资源单元 | CPU、内存、磁盘配置与使用 |
| `oceanbase.GV$OB_TENANTS` | 租户信息 | 租户名、状态、创建时间 |
| `oceanbase.GV$OB_PROCESSLIST` | 会话列表 | 当前连接数、活跃会话 |
| `oceanbase.CDB_OB_TABLE_LOCATIONS` | 副本位置 | 副本分布、副本状态 |
| `oceanbase.CDB_OB_MAJOR_COMPACTION` | 合并信息 | 合并状态、合并耗时 |
| `oceanbase.CDB_OB_BACKUP_JOB_HISTORY` | 备份历史 | 最近备份时间、状态 |
| `oceanbase.GV$OB_SQL_AUDIT` | SQL 审计 | 慢查询统计 |
| `oceanbase.GV$OB_MEMSTORE` | MemStore | 冻结/活跃内存使用 |
| `oceanbase.GV$OB_PLAN_CACHE_STAT` | Plan Cache | 执行计划缓存统计 |
| `oceanbase.GV$OB_SYSSTAT` | 系统统计 | 系统级累积指标 |

---

## 三、巡检采集 SQL

### 3.1 集群节点状态

```sql
SELECT
    SVR_IP,
    SVR_PORT,
    ZONE,
    STATUS,
    START_SERVICE_TIME,
    BUILD_VERSION,
    CPU_CAPACITY,
    CPU_CAPACITY_MAX,
    MEM_CAPACITY,
    MEM_CAPACITY - MEM_ASSIGNED AS mem_free
FROM oceanbase.GV$OB_SERVERS
ORDER BY ZONE, SVR_IP;
```

### 3.2 租户资源使用

```sql
SELECT
    t.TENANT_NAME,
    u.SVR_IP,
    u.SVR_PORT,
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

### 3.3 连接使用率

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS current_conn,
    (SELECT MAX_CONNECTION_LIMIT FROM oceanbase.GV$OB_TENANTS WHERE TENANT_ID = t.TENANT_ID) AS max_conn,
    ROUND(COUNT(*) / NULLIF((SELECT MAX_CONNECTION_LIMIT FROM oceanbase.GV$OB_TENANTS WHERE TENANT_ID = t.TENANT_ID), 0) * 100, 1) AS usage_pct
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME, t.TENANT_ID
ORDER BY usage_pct DESC;
```

### 3.4 活跃会话数

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS active_sessions
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE p.STATE = 'ACTIVE'
  AND t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME
ORDER BY active_sessions DESC;
```

### 3.5 副本状态

```sql
SELECT
    t.TENANT_NAME,
    ROLE,
    REPLICA_STATUS,
    COUNT(*) AS replica_count
FROM oceanbase.CDB_OB_TABLE_LOCATIONS tl
JOIN oceanbase.GV$OB_TENANTS t ON tl.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME, ROLE, REPLICA_STATUS
ORDER BY t.TENANT_NAME, ROLE, REPLICA_STATUS;
```

### 3.6 合并状态

```sql
SELECT
    t.TENANT_NAME,
    MAX(START_TIME) AS last_compaction_start,
    MAX(END_TIME) AS last_compaction_end,
    TIMESTAMPDIFF(SECOND, MAX(START_TIME), MAX(END_TIME)) AS compaction_duration_sec,
    STATUS
FROM oceanbase.CDB_OB_MAJOR_COMPACTION mc
JOIN oceanbase.GV$OB_TENANTS t ON mc.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME, STATUS
ORDER BY last_compaction_start DESC;
```

### 3.7 备份状态

```sql
SELECT
    t.TENANT_NAME,
    MAX(START_TIMESTAMP) AS last_backup_start,
    MAX(END_TIMESTAMP) AS last_backup_end,
    STATUS,
    RESULT
FROM oceanbase.CDB_OB_BACKUP_JOB_HISTORY bh
JOIN oceanbase.GV$OB_TENANTS t ON bh.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND START_TIMESTAMP > DATE_SUB(NOW(), INTERVAL 7 DAY)
GROUP BY t.TENANT_NAME, STATUS, RESULT
ORDER BY last_backup_start DESC;
```

### 3.8 慢查询统计

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS slow_query_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(MAX(ELAPSED_TIME) / 1000000, 3) AS max_elapsed_sec
FROM oceanbase.GV$OB_SQL_AUDIT sa
JOIN oceanbase.GV$OB_TENANTS t ON sa.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND REQUEST_TIME > DATE_SUB(NOW(), INTERVAL 1 HOUR)
  AND ELAPSED_TIME > 1000000
  AND IS_INNER_SQL = 0
GROUP BY t.TENANT_NAME
ORDER BY slow_query_count DESC;
```

### 3.9 锁等待

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS lock_wait_count,
    ROUND(MAX(WAIT_TIME_MICRO) / 1000000, 3) AS max_wait_sec
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND p.STATE = 'ACTIVE'
  AND p.INFO IS NOT NULL
  AND (UPPER(p.INFO) LIKE '%LOCK%' OR UPPER(p.INFO) LIKE '%WAIT%')
GROUP BY t.TENANT_NAME;
```

### 3.10 长事务

```sql
SELECT
    t.TENANT_NAME,
    COUNT(*) AS long_trx_count,
    ROUND(MAX(TIMESTAMPDIFF(SECOND, p.TIME, NOW())), 0) AS max_trx_duration_sec
FROM oceanbase.GV$OB_PROCESSLIST p
JOIN oceanbase.GV$OB_TENANTS t ON p.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND p.STATE = 'ACTIVE'
  AND TIMESTAMPDIFF(SECOND, p.TIME, NOW()) > 60
GROUP BY t.TENANT_NAME
ORDER BY long_trx_count DESC;
```

### 3.11 MemStore 使用率

```sql
SELECT
    t.TENANT_NAME,
    SUM(TOTAL) AS total_memstore,
    SUM(USED) AS used_memstore,
    ROUND(SUM(USED) / NULLIF(SUM(TOTAL), 0) * 100, 2) AS memstore_usage_pct
FROM oceanbase.GV$OB_MEMSTORE ms
JOIN oceanbase.GV$OB_TENANTS t ON ms.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME
ORDER BY memstore_usage_pct DESC;
```

### 3.12 Plan Cache 命中率

```sql
SELECT
    t.TENANT_NAME,
    SUM(HIT_COUNT) AS total_hits,
    SUM(HIT_COUNT + MISS_COUNT) AS total_accesses,
    ROUND(SUM(HIT_COUNT) / NULLIF(SUM(HIT_COUNT + MISS_COUNT), 0) * 100, 2) AS plan_cache_hit_ratio_pct
FROM oceanbase.GV$OB_PLAN_CACHE_STAT pcs
JOIN oceanbase.GV$OB_TENANTS t ON pcs.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
GROUP BY t.TENANT_NAME
ORDER BY plan_cache_hit_ratio_pct ASC;
```

### 3.13 无主键表

```sql
SELECT
    t.TENANT_NAME,
    d.DATABASE_NAME,
    tb.TABLE_NAME
FROM oceanbase.CDB_TABLES tb
JOIN oceanbase.CDB_OBJECTS o ON tb.TABLE_ID = o.OBJECT_ID
JOIN oceanbase.GV$OB_TENANTS t ON tb.TENANT_ID = t.TENANT_ID
LEFT JOIN oceanbase.CDB_TAB_COLUMNS tc
    ON tb.TABLE_ID = tc.TABLE_ID AND tc.COLUMN_KEY = 'PRI'
WHERE t.TENANT_NAME NOT IN ('sys', 'oceanbase')
  AND tb.TABLE_TYPE = 'BASE TABLE'
  AND tc.COLUMN_ID IS NULL
LIMIT 100;
```

---

## 四、统一阈值评估表

| 检查项 | 正常范围 | 警告阈值 | 严重阈值 | 评估方向 |
|--------|---------|---------|---------|---------|
| 节点在线状态 | 全部 ACTIVE | 有非 ACTIVE 节点 | 有节点异常下线 | 状态异常 |
| 连接使用率 | < 70% | 70% ~ 85% | > 85% | 越高越危险 |
| 活跃会话数 | < 50 | 50 ~ 100 | > 100 | 越高越危险 |
| 副本状态异常数 | 0 | 1 ~ 5 | > 5 | 越高越危险 |
| 合并状态 | 成功 | 合并中 | 合并失败 | 状态异常 |
| 合并耗时 | < 300s | 300s ~ 900s | > 900s | 越高越危险 |
| 最近备份 | 24h 内 | 24h ~ 72h | > 72h | 越久越危险 |
| 备份状态 | 成功 | 无 | 失败 | 状态异常 |
| 慢查询数(1h) | < 10 | 10 ~ 50 | > 50 | 越高越危险 |
| 锁等待数 | 0 | 1 ~ 5 | > 5 | 越高越危险 |
| 长事务数 | 0 | 1 ~ 3 | > 3 | 越高越危险 |
| MemStore 使用率 | < 70% | 70% ~ 85% | > 85% | 越高越危险 |
| Plan Cache 命中率 | > 90% | 70% ~ 90% | < 70% | 越低越危险 |
| 无主键表数 | 0 | 1 ~ 5 | > 5 | 越高越危险 |

---

## 五、报告输出模板

```text
# OceanBase MySQL 租户巡检报告
> 实例: {instance_host} | 时间: {timestamp}
> 租户范围: {tenant_name 或 "所有 MySQL 租户"}
> 概览: 共检查 N 项 | 严重 X 项 | 警告 Y 项 | 正常 Z 项

## 集群节点状态
{节点列表，含状态、版本、上线时间}

## 各租户巡检详情

### 租户: {tenant_name}
| 检查项 | 当前值 | 状态 | 阈值 |
|--------|--------|------|------|
| 连接使用率 | 45% | ok | 警告>70% 严重>85% |
| 活跃会话数 | 12 | ok | 警告>50 严重>100 |
| 副本状态异常 | 0 | ok | 警告>0 严重>5 |
| 合并耗时 | 120s | ok | 警告>300s 严重>900s |
| 最近备份 | 6h 前 | ok | 警告>24h 严重>72h |
| 慢查询数(1h) | 3 | ok | 警告>10 严重>50 |
| 锁等待数 | 0 | ok | 警告>0 严重>5 |
| 长事务数 | 1 | warning | 警告>0 严重>3 |
| MemStore 使用率 | 65% | ok | 警告>70% 严重>85% |
| Plan Cache 命中率 | 95.2% | ok | 警告<90% 严重<70% |
| 无主键表数 | 0 | ok | 警告>0 严重>5 |

## 建议
- **critical 项**：列出当前值与严重阈值，提示需立即处理
- **warning 项**：列出当前值与警告阈值，提示建议关注
- 无主键表列表（如有）：列出数据库名、表名
```

---

## 六、异常处理
- 单条采集 SQL 失败不影响整体，该维度标记 `unknown` 后继续其余采集。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 视图不存在时，提示确认版本兼容性（需 OceanBase 4.x MySQL 租户）。
- 租户不存在或无数据时，提示检查租户名或范围。
- 本技能仅做只读查询，不执行任何 DDL/DML，单次执行耗时 ≤5s，无第三方依赖、无常驻逻辑。

## 七、输出格式
- 结构化输出巡检报告，包含：
  - 集群节点状态总览
  - 各租户巡检详情表（含当前值、状态、阈值）
  - 异常项汇总（critical / warning 分级）
  - 优化建议（参考，不执行）
- 标注租户模式为 MySQL 租户及巡检时间
- 支持 Markdown / HTML 两种格式输出