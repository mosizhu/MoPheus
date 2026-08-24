---
name: "db-oceanbase-plan-tuning-mysql"
description: "OceanBase MySQL 租户执行计划调优技能。核心能力：执行计划解读（gv$plan_cache_plan_explain / explain plan）、SQL Plan Baseline 管理（SPM 基线创建/绑定/删除）、执行计划演进（SPM 自动演进/手动演进）、计划缓存分析（命中率/淘汰/内存）、优化器统计信息管理（收集/刷新/过期检测）、Hint 绑定与计划对比。适用场景：OceanBase MySQL 租户执行计划异常诊断、SQL 计划回归修复、统计信息管理、计划缓存优化、SPM 基线建立与维护。功能限制：本技能仅做查询分析与方案设计，不执行 DDL 变更、不修改 SQL、不绑定执行计划、不刷新统计信息、不调整系统参数。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标 OceanBase 实例地址（host:port）"
  - name: "tenant_name"
    type: "string"
    required: true
    default: ""
    desc: "目标 MySQL 租户名"
  - name: "sql_id"
    type: "string"
    required: false
    default: ""
    desc: "指定 SQL_ID 进行深度执行计划分析（可选，不填则分析当前租户整体计划缓存状态）"
  - name: "plan_type"
    type: "string"
    required: false
    default: "diagnose"
    desc: "方案类型：diagnose（诊断当前执行计划）/ baseline（SPM 基线管理）/ stats（统计信息管理）/ full（全链路调优方案）"
support_db: oceanbase-4.x-mysql
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase MySQL 租户执行计划调优

本技能为只读查询与执行计划调优方案设计技能，基于 OceanBase 4.x MySQL 租户进行执行计划分析、SQL Plan Baseline（SPM）管理、计划缓存诊断、优化器统计信息管理，产出结构化执行计划调优方案（不执行任何变更操作）。仅适用于 MySQL 租户模式。

---

## 核心能力
- 执行计划解读：通过 `gv$plan_cache_plan_explain` 和 `EXPLAIN` 获取执行计划，分析算子类型、代价估算、行数估算
- SQL Plan Baseline（SPM）管理：基线查看、创建、绑定、删除、演进方案设计
- 执行计划演进：SPM 自动演进/手动演进配置与方案设计
- 计划缓存分析：计划缓存命中率、淘汰率、内存占用、缓存大小配置
- 优化器统计信息管理：统计信息收集刷新策略、过期检测、直方图管理
- Hint 绑定与计划对比：Outline 绑定方案设计、多计划对比分析
- 执行计划变更检测：历史计划对比、计划回归识别

## 适用场景
- OceanBase MySQL 租户 SQL 执行计划异常诊断（计划走偏、计划退化）
- SQL 计划回归修复（版本升级后计划变差）
- 统计信息收集与刷新策略制定
- 计划缓存命中率低、缓存淘汰频繁问题排查
- SPM 基线建立与维护（固化优质执行计划）
- 执行计划演进状态查询与方案设计
- 全表扫描、索引失效、JOIN 顺序不合理等执行计划问题排查

## 功能限制 / 安全边界
- 不执行 DDL 变更（不创建/删除索引）
- 不修改 SQL 语句
- 不绑定执行计划（不执行 CREATE OUTLINE / ALTER BASELINE 等）
- 不刷新统计信息（不执行 ANALYZE TABLE / DBMS_STATS）
- 不调整系统参数（不执行 ALTER SYSTEM SET）
- 不清除计划缓存（不执行 ALTER SYSTEM FLUSH PLAN CACHE）
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x MySQL 租户，Oracle 租户请使用 `db-oceanbase-plan-tuning-oracle`

---

## 一、推理框架：执行计划调优链

```
用户提出 OceanBase MySQL 租户执行计划调优需求
    |
    v
[1] 环境信息采集
    | 租户信息（名称/模式/状态/资源规格）
    | 计划缓存状态（命中率/淘汰率/总大小/已用大小）
    | 优化器参数（optimizer/parallel/hint 相关）
    | 统计信息状态（过期表/缺失统计信息）
    v
[2] 问题定位
    | 指定 SQL_ID → 深度执行计划分析（算子链/代价/行数估算）
    | 无指定 SQL_ID → 全租户执行计划健康度扫描
    | 识别问题类型：全表扫描、索引失效、JOIN 乱序、统计信息过时
    | 计划缓存问题：命中率低、淘汰频繁、缓存不足
    v
[3] 根因分析
    | 统计信息过时 → 统计信息收集方案
    | 计划缓存污染 → 缓存淘汰策略/缓存大小调整方案
    | 优化器选错计划 → SPM 基线绑定方案
    | 执行计划退化 → 计划演进方案
    | 索引缺失/不合理 → 索引建议
    v
[4] 方案设计
    | SPM 基线管理方案（创建/绑定/演进）
    | 统计信息刷新方案
    | 计划缓存优化方案
    | Outline/Hint 绑定方案
    | 索引优化建议
    v
[5] 产出执行计划调优方案文档
```

---

## 二、核心采集视图与 SQL

### 2.1 租户基本信息

```sql
-- 租户信息
SELECT
    TENANT_NAME,
    TENANT_TYPE,
    COMPATIBILITY_MODE,
    STATUS,
    CREATE_TIME
FROM oceanbase.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}';

-- 租户资源规格
SELECT
    t.TENANT_NAME,
    u.ZONE,
    ROUND(u.MAX_CPU, 2) AS max_cpu,
    ROUND(u.MIN_CPU, 2) AS min_cpu,
    ROUND(u.MAX_MEMORY / 1024 / 1024 / 1024, 2) AS max_mem_gb,
    ROUND(u.LOG_DISK_SIZE / 1024 / 1024 / 1024, 2) AS log_disk_gb
FROM oceanbase.GV$OB_UNITS u
JOIN oceanbase.DBA_OB_TENANTS t ON u.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME = '${tenant_name}'
ORDER BY u.ZONE;
```

### 2.2 计划缓存整体状态

```sql
-- 计划缓存统计概览
SELECT
    TENANT_NAME,
    DB_NAME,
    PLAN_NUM,
    MEM_USED,
    MEM_HOLD,
    ROUND(MEM_USED / MEM_HOLD * 100, 2) AS mem_usage_pct,
    ACCESS_COUNT,
    HIT_COUNT,
    ROUND(HIT_COUNT / NULLIF(ACCESS_COUNT, 0) * 100, 2) AS hit_rate_pct,
    MISS_COUNT,
    EVICTION_COUNT
FROM oceanbase.GV$PLAN_CACHE_STAT
WHERE TENANT_NAME = '${tenant_name}';

-- 计划缓存命中率趋势（按库统计）
SELECT
    TENANT_NAME,
    DB_NAME,
    PLAN_NUM,
    ROUND(MEM_USED / 1024 / 1024, 2) AS mem_used_mb,
    ROUND(MEM_HOLD / 1024 / 1024, 2) AS mem_hold_mb,
    ROUND(HIT_COUNT / NULLIF(ACCESS_COUNT, 0) * 100, 2) AS hit_rate_pct,
    EVICTION_COUNT
FROM oceanbase.GV$PLAN_CACHE_STAT
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY hit_rate_pct ASC;
```

### 2.3 计划缓存中 SQL 详情

```sql
-- 计划缓存中高消耗 SQL（按执行次数 × 平均耗时排序）
SELECT
    SQL_ID,
    PLAN_ID,
    PLAN_HASH,
    STATEMENT,
    EXECUTIONS,
    ROUND(ELAPSED_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_elapsed_sec,
    ROUND(CPU_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_cpu_sec,
    ROUND(GET_PLAN_TIME / NULLIF(EXECUTIONS, 0) / 1000, 2) AS avg_get_plan_ms,
    HIT_COUNT,
    ROUND(HIT_COUNT / NULLIF(EXECUTIONS, 0) * 100, 2) AS plan_hit_rate_pct,
    OUTLINE_DATA
FROM oceanbase.GV$PLAN_CACHE_PLAN_STAT
WHERE TENANT_NAME = '${tenant_name}'
  AND EXECUTIONS > 0
ORDER BY avg_elapsed_sec DESC
LIMIT 20;

-- 计划缓存中高 CPU 消耗 SQL
SELECT
    SQL_ID,
    PLAN_ID,
    PLAN_HASH,
    STATEMENT,
    EXECUTIONS,
    ROUND(CPU_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_cpu_sec,
    ROUND(ELAPSED_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_elapsed_sec,
    HIT_COUNT,
    ROUND(HIT_COUNT / NULLIF(EXECUTIONS, 0) * 100, 2) AS plan_hit_rate_pct
FROM oceanbase.GV$PLAN_CACHE_PLAN_STAT
WHERE TENANT_NAME = '${tenant_name}'
  AND EXECUTIONS > 0
ORDER BY avg_cpu_sec DESC
LIMIT 20;
```

### 2.4 指定 SQL_ID 执行计划深度分析

```sql
-- 获取指定 SQL_ID 的执行计划
SELECT
    PLAN_ID,
    PLAN_HASH,
    OPERATOR,
    NAME,
    ROWS,
    COST,
    PROPERTY,
    DEPTH,
    FILTER_PREDICATES,
    ACCESS_PREDICATES,
    OUTPUT_FILTER,
    OUTPUT
FROM oceanbase.GV$PLAN_CACHE_PLAN_EXPLAIN
WHERE TENANT_NAME = '${tenant_name}'
  AND PLAN_ID IN (
      SELECT DISTINCT PLAN_ID
      FROM oceanbase.GV$PLAN_CACHE_PLAN_STAT
      WHERE SQL_ID = '${sql_id}'
        AND TENANT_NAME = '${tenant_name}'
  )
ORDER BY PLAN_ID, DEPTH;

-- 获取指定 SQL_ID 的完整 SQL 文本
SELECT
    SQL_ID,
    PLAN_ID,
    PLAN_HASH,
    STATEMENT,
    EXECUTIONS,
    ROUND(ELAPSED_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_elapsed_sec,
    ROUND(CPU_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_cpu_sec,
    ROUND(QUEUE_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_queue_sec,
    ROUND(GET_PLAN_TIME / NULLIF(EXECUTIONS, 0) / 1000, 2) AS avg_get_plan_ms,
    ROUND(EXECUTE_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_execute_sec,
    ROUND(ROW_CACHE_HIT / NULLIF(ROW_CACHE_HIT + BLOOM_FILTER_CACHE_HIT + BLOCK_INDEX_CACHE_HIT + BLOCK_CACHE_HIT + DISK_READS, 0) * 100, 2) AS cache_hit_rate_pct,
    ROUND(APPLICATION_WAIT_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_app_wait_sec,
    ROUND(CONCURRENCY_WAIT_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_concurrency_wait_sec,
    OUTLINE_DATA
FROM oceanbase.GV$PLAN_CACHE_PLAN_STAT
WHERE TENANT_NAME = '${tenant_name}'
  AND SQL_ID = '${sql_id}';

-- 获取指定 SQL_ID 的多个执行计划对比
SELECT
    PLAN_ID,
    PLAN_HASH,
    SCHEMA_VERSION,
    EXECUTIONS,
    ROUND(ELAPSED_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_elapsed_sec,
    ROUND(CPU_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_cpu_sec,
    FIRST_LOAD_TIME,
    LAST_ACTIVE_TIME,
    IS_BIND_SENSITIVE,
    IS_BIND_AWARE
FROM oceanbase.GV$PLAN_CACHE_PLAN_STAT
WHERE TENANT_NAME = '${tenant_name}'
  AND SQL_ID = '${sql_id}'
ORDER BY FIRST_LOAD_TIME DESC;
```

### 2.5 SQL Plan Baseline（SPM）管理

```sql
-- 查看 SQL Plan Baseline
SELECT
    TENANT_NAME,
    SQL_ID,
    PLAN_ID,
    PLAN_HASH_VALUE,
    SQL_TEXT,
    PLAN_LINE_ID,
    PLAN_OPERATION,
    PLAN_OPTIONS,
    PLAN_OBJECT_OWNER,
    PLAN_OBJECT_NAME,
    PLAN_COST,
    PLAN_CARDINALITY,
    ENABLED,
    ACCEPTED,
    FIXED,
    REPRODUCED,
    AUTOPURGE,
    ORIGIN,
    CREATED,
    LAST_MODIFIED
FROM oceanbase.DBA_SQL_PLAN_BASELINES
WHERE TENANT_NAME = '${tenant_name}'
  AND SQL_ID = '${sql_id}'
ORDER BY PLAN_ID, PLAN_LINE_ID;

-- 查看所有 SPM 基线概览
SELECT
    TENANT_NAME,
    SQL_ID,
    PLAN_HASH_VALUE,
    SQL_TEXT,
    ENABLED,
    ACCEPTED,
    FIXED,
    ORIGIN,
    CREATED,
    LAST_MODIFIED
FROM oceanbase.DBA_SQL_PLAN_BASELINES
WHERE TENANT_NAME = '${tenant_name}'
  AND PLAN_LINE_ID = 0
ORDER BY CREATED DESC
LIMIT 50;
```

### 2.6 Outline（执行计划绑定）

```sql
-- 查看已有 Outline
SELECT
    TENANT_NAME,
    OUTLINE_NAME,
    OUTLINE_ID,
    SQL_ID,
    SQL_TEXT,
    OUTLINE_CONTENT,
    OUTLINE_TARGET,
    ENABLED,
    VISIBLE_SIGNATURE,
    CREATED,
    LAST_MODIFIED
FROM oceanbase.DBA_OUTLINES
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY CREATED DESC
LIMIT 50;

-- 查看指定 SQL_ID 的 Outline
SELECT
    TENANT_NAME,
    OUTLINE_NAME,
    OUTLINE_ID,
    SQL_ID,
    SQL_TEXT,
    OUTLINE_CONTENT,
    OUTLINE_TARGET,
    ENABLED,
    VISIBLE_SIGNATURE
FROM oceanbase.DBA_OUTLINES
WHERE TENANT_NAME = '${tenant_name}'
  AND SQL_ID = '${sql_id}';
```

### 2.7 优化器统计信息

```sql
-- 统计信息过期表（数据变化超过 10%）
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    TABLE_ROWS,
    AVG_ROW_LENGTH,
    DATA_LENGTH,
    INDEX_LENGTH,
    ROUND(DATA_FREE / 1024 / 1024, 2) AS data_free_mb,
    CREATE_TIME,
    UPDATE_TIME,
    CASE
        WHEN UPDATE_TIME IS NULL THEN 'never_collected'
        WHEN UPDATE_TIME < DATE_SUB(NOW(), INTERVAL 7 DAY) THEN 'stale'
        ELSE 'fresh'
    END AS stats_status
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('oceanbase', 'mysql', 'information_schema', 'performance_schema')
  AND TABLE_TYPE = 'BASE TABLE'
ORDER BY
    CASE
        WHEN UPDATE_TIME IS NULL THEN 0
        WHEN UPDATE_TIME < DATE_SUB(NOW(), INTERVAL 7 DAY) THEN 1
        ELSE 2
    END,
    (DATA_LENGTH + INDEX_LENGTH) DESC
LIMIT 50;

-- 统计信息收集历史
SELECT
    TENANT_NAME,
    DATABASE_NAME,
    TABLE_NAME,
    STATUS,
    START_TIME,
    END_TIME,
    TIMESTAMPDIFF(SECOND, START_TIME, END_TIME) AS duration_seconds,
    MODIFIED_COUNT,
    RESULT_INFO
FROM oceanbase.DBA_OB_TABLE_STAT_STALE_INFO
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY START_TIME DESC
LIMIT 50;

-- 直方图信息
SELECT
    TENANT_NAME,
    DATABASE_NAME,
    TABLE_NAME,
    COLUMN_NAME,
    HISTOGRAM_TYPE,
    SAMPLE_SIZE,
    NUM_BUCKETS,
    NUM_NULLS,
    LAST_ANALYZED
FROM oceanbase.DBA_TAB_COL_STATISTICS
WHERE TENANT_NAME = '${tenant_name}'
  AND HISTOGRAM_TYPE != 'NONE'
ORDER BY LAST_ANALYZED DESC
LIMIT 50;
```

### 2.8 优化器参数

```sql
-- 优化器相关参数
SELECT
    TENANT_NAME,
    NAME,
    VALUE,
    DATA_TYPE,
    INFO,
    EDIT_LEVEL
FROM oceanbase.GV$OB_PARAMETERS
WHERE TENANT_NAME = '${tenant_name}'
  AND (
      NAME LIKE '%optimizer%'
      OR NAME LIKE '%parallel%'
      OR NAME LIKE '%plan_cache%'
      OR NAME LIKE '%hint%'
      OR NAME LIKE '%stats%'
      OR NAME LIKE '%histogram%'
  )
ORDER BY NAME;

-- 计划缓存相关参数
SELECT
    TENANT_NAME,
    NAME,
    VALUE,
    DATA_TYPE,
    INFO
FROM oceanbase.GV$OB_PARAMETERS
WHERE TENANT_NAME = '${tenant_name}'
  AND NAME IN (
      'plan_cache_evict_interval',
      'plan_cache_high_watermark',
      'plan_cache_low_watermark',
      'plan_cache_percentage',
      'ob_plan_cache_percentage',
      'plan_cache_auto_flush_interval'
  )
ORDER BY NAME;
```

### 2.9 执行计划异常检测

```sql
-- 全表扫描 SQL 检测（来自 sql_audit）
SELECT
    SQL_ID,
    QUERY_SQL,
    EXECUTIONS,
    ROUND(AVG_ELAPSED_TIME / 1000000, 4) AS avg_elapsed_sec,
    ROUND(AVG_EXECUTE_TIME / 1000000, 4) AS avg_execute_sec,
    ROUND(AVG_ROW_PROCESSED) AS avg_rows,
    ROUND(AVG_AFFECTED_ROWS) AS avg_affected_rows,
    ROUND(AVG_RETURN_ROWS) AS avg_return_rows,
    ROUND(AVG_DISK_READS) AS avg_disk_reads,
    ROUND(AVG_MEMSTORE_READ_ROW_COUNT) AS avg_memstore_rows,
    ROUND(AVG_SSSTORE_READ_ROW_COUNT) AS avg_ssstore_rows,
    IS_HIT_PLAN_CACHE,
    PLAN_HASH
FROM oceanbase.GV$OB_SQL_AUDIT
WHERE TENANT_NAME = '${tenant_name}'
  AND REQUEST_TIME >= DATE_SUB(NOW(), INTERVAL 1 HOUR)
  AND AVG_SSSTORE_READ_ROW_COUNT > 10000
  AND AVG_RETURN_ROWS < 1000
ORDER BY avg_elapsed_sec DESC
LIMIT 20;

-- 计划缓存命中率低（< 90%）的 SQL
SELECT
    SQL_ID,
    STATEMENT,
    PLAN_ID,
    PLAN_HASH,
    EXECUTIONS,
    HIT_COUNT,
    ROUND(HIT_COUNT / NULLIF(EXECUTIONS, 0) * 100, 2) AS hit_rate_pct,
    ROUND(ELAPSED_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_elapsed_sec
FROM oceanbase.GV$PLAN_CACHE_PLAN_STAT
WHERE TENANT_NAME = '${tenant_name}'
  AND EXECUTIONS > 100
  AND HIT_COUNT / NULLIF(EXECUTIONS, 0) < 0.9
ORDER BY avg_elapsed_sec DESC
LIMIT 20;
```

---

## 三、执行计划解读方法

### 3.1 执行计划算子类型速查

| 算子名称 | 含义 | 常见问题 | 优化方向 |
|----------|------|---------|---------|
| TABLE SCAN | 全表扫描 | 大表全表扫描、行数估算偏差大 | 添加索引、更新统计信息 |
| TABLE GET | 主键/索引精确查找 | 索引不回表（covering） | 确认索引覆盖 |
| TABLE SCAN (RANGE) | 索引范围扫描 | 范围过大导致回表多 | 优化索引列顺序 |
| NESTED-LOOP JOIN | 嵌套循环连接 | 驱动表行数多、内表无索引 | 调整 JOIN 顺序、加索引 |
| HASH JOIN | 哈希连接 | 内存不足溢出到磁盘 | 增大 join_buffer_size |
| MERGE JOIN | 归并连接 | 排序开销大 | 利用索引避免排序 |
| SORT | 排序 | 内存排序/磁盘排序 | 添加索引消除排序 |
| SUBPLAN FILTER | 子查询过滤 | 子查询执行次数多 | 改写为 JOIN |
| EXCHANGE | 数据重分布 | 跨节点传输开销大 | 调整分区策略 |
| WINDOW FUNCTION | 窗口函数 | 全量数据排序 | 分区裁剪、限制窗口范围 |

### 3.2 执行计划分析要点

```text
1. 查看执行计划开销（COST）：COST 越高表示估算代价越大
2. 确认算子类型：TABLE SCAN 表示全表扫描，TABLE GET 表示索引查找
3. 检查行数估算（ROWS）：与实际返回行数偏差大 = 统计信息过时
4. 追踪数据流向：从最内侧算子到最外侧算子逐层分析
5. 检查 FILTER 位置：过滤条件是否尽早应用（谓词下推）
6. 分析 JOIN 顺序：小表驱动大表，内表有索引
7. 确认分布式执行：EXCHANGE 算子检查跨节点传输
```

### 3.3 EXPLAIN 获取执行计划

```sql
-- 获取当前执行计划（不实际执行）
EXPLAIN
SELECT /*+ ... */ ...;

-- 获取实际执行计划（会实际执行并采集统计信息）
EXPLAIN ANALYZE
SELECT /*+ ... */ ...;

-- 获取格式化输出（JSON / TREE / TRADITIONAL）
EXPLAIN FORMAT=JSON
SELECT ...;
```

---

## 四、SQL Plan Baseline（SPM）管理

### 4.1 SPM 基线管理流程

```
SQL 执行 → 优化器生成计划 → 检查 Baseline
    |
    ├── 有 Baseline 且计划匹配 → 使用 Baseline 中的计划
    ├── 有 Baseline 但计划不匹配 → 生成新计划（标记为 UNACCEPTED）→ 演进验证
    └── 无 Baseline → 正常生成计划（首次执行后自动创建 Baseline）
```

### 4.2 SPM 基线创建方案

```sql
-- 方式一：从计划缓存中加载（推荐，将当前优质计划固化为基线）
-- 在 sys 租户执行：
CALL DBMS_SPM.LOAD_PLANS_FROM_CURSOR_CACHE(
    sql_id          => '${sql_id}',
    plan_hash_value => ${plan_hash_value},
    enabled         => 'YES',
    fixed           => 'NO'
);

-- 方式二：从 SQL 调优集（STS）加载
CALL DBMS_SPM.LOAD_PLANS_FROM_SQLSET(
    sqlset_name  => '${sqlset_name}',
    basic_filter => 'sql_id = ''${sql_id}'''
);

-- 方式三：手动创建基线（通过 SQL_TEXT）
CALL DBMS_SPM.LOAD_PLANS_FROM_CURSOR_CACHE(
    sql_id => '${sql_id}'
);
```

### 4.3 SPM 基线管理操作

```sql
-- 查看基线详情
SELECT
    SQL_HANDLE,
    PLAN_NAME,
    SQL_TEXT,
    ENABLED,
    ACCEPTED,
    FIXED,
    ORIGIN,
    CREATED,
    LAST_MODIFIED,
    LAST_EXECUTED,
    EXECUTIONS,
    ELAPSED_TIME,
    CPU_TIME,
    BUFFER_GETS
FROM oceanbase.DBA_SQL_PLAN_BASELINES
WHERE SQL_HANDLE = '${sql_handle}';

-- 禁用基线（让优化器不再使用该计划）
CALL DBMS_SPM.ALTER_SQL_PLAN_BASELINE(
    sql_handle   => '${sql_handle}',
    plan_name    => '${plan_name}',
    attribute_name  => 'ENABLED',
    attribute_value => 'NO'
);

-- 固定基线（强制使用该计划，优化器不再生成新计划）
CALL DBMS_SPM.ALTER_SQL_PLAN_BASELINE(
    sql_handle   => '${sql_handle}',
    plan_name    => '${plan_name}',
    attribute_name  => 'FIXED',
    attribute_value => 'YES'
);

-- 删除基线
CALL DBMS_SPM.DROP_SQL_PLAN_BASELINE(
    sql_handle => '${sql_handle}',
    plan_name  => '${plan_name}'
);
```

### 4.4 SPM 演进（Evolution）

```sql
-- 查看未接受的计划（新生成的计划，待演进验证）
SELECT
    SQL_HANDLE,
    PLAN_NAME,
    SQL_TEXT,
    ENABLED,
    ACCEPTED,
    FIXED,
    ORIGIN,
    REPRODUCED,
    CREATED
FROM oceanbase.DBA_SQL_PLAN_BASELINES
WHERE TENANT_NAME = '${tenant_name}'
  AND ACCEPTED = 'NO'
ORDER BY CREATED DESC;

-- 手动演进（验证新计划性能并决定是否接受）
CALL DBMS_SPM.EVOLVE_SQL_PLAN_BASELINE(
    sql_handle => '${sql_handle}',
    plan_name  => '${plan_name}',
    time_limit => 600  -- 验证时间限制（秒）
);

-- 查看演进结果
SELECT
    SQL_HANDLE,
    PLAN_NAME,
    ACCEPTED,
    REPRODUCED,
    LAST_VERIFIED,
    EXECUTIONS,
    ELAPSED_TIME,
    CPU_TIME
FROM oceanbase.DBA_SQL_PLAN_BASELINES
WHERE SQL_HANDLE = '${sql_handle}'
ORDER BY LAST_VERIFIED DESC;
```

### 4.5 SPM 自动演进配置

```sql
-- 查看 SPM 自动演进状态
SELECT
    TENANT_NAME,
    NAME,
    VALUE
FROM oceanbase.GV$OB_PARAMETERS
WHERE TENANT_NAME = '${tenant_name}'
  AND NAME IN (
      'optimizer_capture_sql_plan_baselines',
      'optimizer_use_sql_plan_baselines',
      'auto_spm_evolve_task_interval'
  );

-- 开启自动捕获 SQL Plan Baseline
-- ALTER SYSTEM SET optimizer_capture_sql_plan_baselines = 'ON' TENANT = '${tenant_name}';

-- 开启使用 SQL Plan Baseline
-- ALTER SYSTEM SET optimizer_use_sql_plan_baselines = 'ON' TENANT = '${tenant_name}';

-- 设置自动演进任务间隔（默认 1 天）
-- ALTER SYSTEM SET auto_spm_evolve_task_interval = '1d' TENANT = '${tenant_name}';
```

---

## 五、Outline（执行计划绑定）

### 5.1 Outline 管理

```sql
-- 创建 Outline（绑定执行计划）
-- 通过 EXPLAIN 获取 Outline Data，然后创建 Outline 绑定
CREATE OUTLINE ${outline_name}
ON '${sql_id}'
USING HINT /*+ INDEX(t1 idx_orders_status) LEADING(t1 t2) */;

-- 创建 Outline 并绑定完整 Outline Data（推荐，精确控制计划）
CREATE OUTLINE ${outline_name}
ON '${sql_id}'
USING OUTLINE /*+ BEGIN_OUTLINE_DATA ... END_OUTLINE_DATA */;

-- 删除 Outline
DROP OUTLINE ${outline_name};

-- 禁用/启用 Outline
ALTER OUTLINE ${outline_name} DISABLE;
ALTER OUTLINE ${outline_name} ENABLE;
```

### 5.2 Outline 与 SPM 对比

| 特性 | Outline | SPM Baseline |
|------|---------|-------------|
| 控制粒度 | 精确到每个 Hint | 计划级控制 |
| 自动演进 | 不支持 | 支持（Evolution） |
| 多计划管理 | 一个 Outline 对应一个计划 | 一个 SQL 可多个 Baseline |
| 适用场景 | 精确控制执行计划 | 自动管理计划稳定性 |
| 管理复杂度 | 需要深入了解 Hint 语法 | 自动化程度高 |
| 推荐使用 | 紧急修复计划走偏 | 长期计划稳定性管理 |

---

## 六、优化器统计信息管理

### 6.1 统计信息收集策略

```sql
-- 收集全表统计信息（MySQL 租户）
-- ANALYZE TABLE ${table_name} UPDATE HISTOGRAM ON ${columns} WITH ${buckets} BUCKETS;

-- 收集 Schema 级别统计信息（估算比例采样）
-- ANALYZE TABLE ${table_name} COMPUTE STATISTICS FOR TABLE;

-- 收集指定列直方图
-- ANALYZE TABLE ${table_name} UPDATE HISTOGRAM ON ${column_name} WITH 256 BUCKETS;

-- 查看统计信息收集参数
SELECT
    TENANT_NAME,
    NAME,
    VALUE
FROM oceanbase.GV$OB_PARAMETERS
WHERE TENANT_NAME = '${tenant_name}'
  AND NAME IN (
      'enable_sys_table_ddl',
      'ob_enable_auto_analyze',
      'auto_analyze_duration',
      'auto_analyze_start_time',
      'auto_analyze_target_percentile'
  );
```

### 6.2 统计信息过期检测

```sql
-- 统计信息过期表（数据变化 > 10%）
SELECT
    TENANT_NAME,
    DATABASE_NAME,
    TABLE_NAME,
    PARTITION_NAME,
    STALE_PERCENT,
    ROW_COUNT,
    LAST_ANALYZED,
    MODIFIED_COUNT,
    TABLE_TYPE
FROM oceanbase.DBA_OB_TABLE_STAT_STALE_INFO
WHERE TENANT_NAME = '${tenant_name}'
  AND STALE_PERCENT > 10
ORDER BY STALE_PERCENT DESC;

-- 统计信息缺失表
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    TABLE_ROWS,
    ROUND((DATA_LENGTH + INDEX_LENGTH) / 1024 / 1024 / 1024, 2) AS table_size_gb,
    UPDATE_TIME,
    CASE
        WHEN UPDATE_TIME IS NULL THEN 'NO_STATS'
        WHEN UPDATE_TIME < DATE_SUB(NOW(), INTERVAL 7 DAY) THEN 'STALE'
        ELSE 'OK'
    END AS stats_status
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA NOT IN ('oceanbase', 'mysql', 'information_schema', 'performance_schema')
  AND TABLE_TYPE = 'BASE TABLE'
  AND (UPDATE_TIME IS NULL OR UPDATE_TIME < DATE_SUB(NOW(), INTERVAL 7 DAY))
ORDER BY (DATA_LENGTH + INDEX_LENGTH) DESC
LIMIT 30;
```

### 6.3 统计信息与执行计划关系

```text
统计信息过时 → 行数估算偏差 → 优化器选错 JOIN 顺序/索引 → 执行计划退化

常见症状：
- 执行计划中 ROWS 估算与实际返回行数相差 10 倍以上
- 全表扫描实际只返回少量数据（索引缺失或统计信息未更新）
- JOIN 顺序不合理（大表驱动小表）
- 计划缓存命中率高但执行慢（使用了缓存的差计划）

解决方案：
- 定期收集统计信息（建议业务低峰期）
- 配置自动统计信息收集（ob_enable_auto_analyze）
- 对倾斜数据列收集直方图
- 必要时手动收集特定表的统计信息
```

---

## 七、计划缓存优化

### 7.1 计划缓存诊断

```sql
-- 计划缓存总体健康度
SELECT
    TENANT_NAME,
    DB_NAME,
    PLAN_NUM,
    ROUND(MEM_USED / 1024 / 1024, 2) AS mem_used_mb,
    ROUND(MEM_HOLD / 1024 / 1024, 2) AS mem_hold_mb,
    ROUND(MEM_USED / NULLIF(MEM_HOLD, 0) * 100, 2) AS mem_usage_pct,
    ACCESS_COUNT,
    HIT_COUNT,
    ROUND(HIT_COUNT / NULLIF(ACCESS_COUNT, 0) * 100, 2) AS hit_rate_pct,
    MISS_COUNT,
    EVICTION_COUNT,
    ROUND(EVICTION_COUNT / NULLIF(ACCESS_COUNT, 0) * 100, 4) AS eviction_rate_pct
FROM oceanbase.GV$PLAN_CACHE_STAT
WHERE TENANT_NAME = '${tenant_name}'
ORDER BY hit_rate_pct ASC;

-- 计划缓存中高频淘汰的 SQL
SELECT
    SQL_ID,
    STATEMENT,
    PLAN_ID,
    PLAN_HASH,
    EXECUTIONS,
    HIT_COUNT,
    ROUND(HIT_COUNT / NULLIF(EXECUTIONS, 0) * 100, 2) AS hit_rate_pct,
    ROUND(ELAPSED_TIME / NULLIF(EXECUTIONS, 0) / 1000000, 4) AS avg_elapsed_sec,
    ROUND(GET_PLAN_TIME / NULLIF(EXECUTIONS, 0) / 1000, 2) AS avg_get_plan_ms,
    OUTLINE_DATA
FROM oceanbase.GV$PLAN_CACHE_PLAN_STAT
WHERE TENANT_NAME = '${tenant_name}'
  AND EXECUTIONS > 0
  AND HIT_COUNT / NULLIF(EXECUTIONS, 0) < 0.5
ORDER BY avg_elapsed_sec DESC
LIMIT 20;
```

### 7.2 计划缓存优化方案

```text
问题：计划缓存命中率低（< 90%）
根因分析：
  1. 计划缓存大小不足 → 频繁淘汰
  2. SQL 文本不统一 → 硬解析多（缺少绑定变量）
  3. 统计信息频繁变更 → 计划频繁失效
  4. DDL 操作频繁 → 依赖对象变更导致计划失效

优化方案：
  1. 增大计划缓存：
     -- ALTER SYSTEM SET plan_cache_percentage = 20 TENANT = '${tenant_name}';
  2. 应用层使用绑定变量（避免 SQL 文本拼接）
  3. 减少非必要的 DDL 操作
  4. 使用 SPM 固化优质计划，减少硬解析
```

---

## 八、执行计划调优输出模板

```text
# OceanBase MySQL 租户执行计划调优方案

## 1. 环境概况
- 集群：{cluster_name}
- 租户：{tenant_name}（MySQL 模式）
- 计划缓存：{plan_cache_used_mb} MB / {plan_cache_total_mb} MB（使用率 {mem_usage_pct}%）
- 计划缓存命中率：{hit_rate_pct}%
- 计划数：{plan_num}
- 淘汰次数：{eviction_count}
- 评估时间：{assessment_time}

## 2. 问题诊断

### 2.1 SQL_ID: {sql_id}（如指定）
- SQL 文本：{sql_text_preview}
- 执行次数：{executions}
- 平均耗时：{avg_elapsed_sec}s
- 计划缓存命中率：{plan_hit_rate_pct}%

### 2.2 执行计划分析
| 步骤 | 算子 | 对象名 | 行数估算 | 代价 | 问题 |
|------|------|--------|---------|------|------|
| {step} | {operator} | {name} | {rows} | {cost} | {issue} |

### 2.3 关键发现
- {finding_1}
- {finding_2}
- {finding_3}

## 3. 根因分析
- 问题类型：{problem_type}（全表扫描 / 统计信息过时 / JOIN 顺序不合理 / 计划缓存不足 / 其他）
- 根因：{root_cause}

## 4. 调优方案

### 4.1 统计信息刷新方案
| 表名 | 当前状态 | 建议操作 | 预期效果 |
|------|---------|---------|---------|
| {table} | {status} | {action} | {effect} |

### 4.2 SPM 基线管理方案
| SQL_ID | 当前计划 | 目标计划 | 操作 | 说明 |
|--------|---------|---------|------|------|
| {sql_id} | {current_plan_hash} | {target_plan_hash} | {spm_action} | {note} |

### 4.3 Outline 绑定方案（如需要）
| SQL_ID | Outline 名称 | Hint 内容 | 说明 |
|--------|-------------|-----------|------|
| {sql_id} | {outline_name} | {hint} | {note} |

### 4.4 计划缓存优化方案
| 优化项 | 当前值 | 建议值 | 说明 |
|--------|--------|--------|------|
| {param} | {current_value} | {suggested_value} | {reason} |

### 4.5 索引建议
| 表名 | 建议索引 | 索引类型 | 预期效果 |
|------|---------|---------|---------|
| {table} | {index_cols} | {index_type} | {effect} |

## 5. 风险提示
- {risk_1}
- {risk_2}

## 6. 执行计划对比（如有多个计划）
| 计划 | PLAN_HASH | 平均耗时 | 行数估算 | 代价 | 状态 |
|------|-----------|---------|---------|------|------|
| {plan_1} | {hash_1} | {time_1} | {rows_1} | {cost_1} | {status_1} |
| {plan_2} | {hash_2} | {time_2} | {rows_2} | {cost_2} | {status_2} |
```

---

## 九、异常处理
- 计划缓存视图不存在时，提示确认版本兼容性（需 OceanBase 4.x MySQL 租户）。
- 租户不存在或非 MySQL 模式时，提示用户确认租户名和模式。
- SQL_ID 查询无结果时，提示确认 SQL_ID 是否正确，或扩大时间范围在 `gv$ob_sql_audit` 中查找。
- DBA_SQL_PLAN_BASELINES 视图为空时，提示该租户尚未启用 SPM 或未创建基线。
- 统计信息视图为空时，提示确认统计信息收集功能是否已启用。
- 本技能仅做只读查询与方案设计，不执行任何 DDL、不创建/修改 Outline、不绑定 Baseline、不调整参数，单次执行耗时 ≤10s，无第三方依赖、无常驻逻辑。

## 十、输出格式
- 结构化输出执行计划调优方案，包含：
  - 环境概况（租户信息/计划缓存状态/命中率）
  - 问题诊断（指定 SQL_ID 深度分析或全租户健康度扫描）
  - 执行计划分析（算子链/代价/行数估算/关键发现）
  - 根因分析（统计信息过时/计划缓存不足/优化器选错计划/索引缺失）
  - 调优方案（统计信息刷新/SPM 基线管理/Outline 绑定/计划缓存优化/索引建议）
  - 风险提示与执行计划对比
- 标注租户模式为 MySQL 租户及评估时间