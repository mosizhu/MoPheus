---
name: "db-oceanbase-plan-tuning-oracle"
description: "OceanBase Oracle 租户执行计划调优技能。核心能力：执行计划解读（gv$plan_cache_plan_explain / explain plan）、SQL Plan Baseline 管理（SPM 基线创建/绑定/删除）、执行计划演进（SPM 自动演进/手动演进）、计划缓存分析（命中率/淘汰/内存）、优化器统计信息管理（DBMS_STATS 收集/刷新/过期检测）、Hint 绑定与计划对比。适用场景：OceanBase Oracle 租户执行计划异常诊断、SQL 计划回归修复、统计信息管理、计划缓存优化、SPM 基线建立与维护。功能限制：本技能仅做查询分析与方案设计，不执行 DDL 变更、不修改 SQL、不绑定执行计划、不刷新统计信息、不调整系统参数。"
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
    desc: "目标 Oracle 租户名"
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
support_db: oceanbase-4.x-oracle
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase Oracle 租户执行计划调优

本技能为只读查询与执行计划调优方案设计技能，基于 OceanBase 4.x Oracle 租户进行执行计划分析、SQL Plan Baseline（SPM）管理、计划缓存诊断、优化器统计信息管理（DBMS_STATS），产出结构化执行计划调优方案（不执行任何变更操作）。仅适用于 Oracle 租户模式。

---

## 核心能力
- 执行计划解读：通过 `SYS.GV$PLAN_CACHE_PLAN_EXPLAIN` 和 `EXPLAIN PLAN` 获取执行计划，分析算子类型、代价估算、行数估算
- SQL Plan Baseline（SPM）管理：基线查看、创建、绑定、删除、演进方案设计
- 执行计划演进：SPM 自动演进/手动演进配置与方案设计
- 计划缓存分析：计划缓存命中率、淘汰率、内存占用、缓存大小配置
- 优化器统计信息管理：DBMS_STATS 统计信息收集刷新策略、过期检测、直方图管理
- Hint 绑定与计划对比：Outline 绑定方案设计、多计划对比分析
- 执行计划变更检测：历史计划对比、计划回归识别
- Oracle 租户特有：PL/SQL 对象执行计划分析、DBMS_STATS 高级统计、序列/同义词/DBLink 对执行计划的影响

## 适用场景
- OceanBase Oracle 租户 SQL 执行计划异常诊断（计划走偏、计划退化）
- SQL 计划回归修复（版本升级后计划变差）
- 统计信息收集与刷新策略制定（DBMS_STATS 管理）
- 计划缓存命中率低、缓存淘汰频繁问题排查
- SPM 基线建立与维护（固化优质执行计划）
- 执行计划演进状态查询与方案设计
- 全表扫描、索引失效、JOIN 顺序不合理等执行计划问题排查
- Oracle 租户特有对象（包/存储过程/函数/序列）的执行计划问题
- DBMS_STATS 高级统计信息管理（分区级统计、增量统计、并发统计）

## 功能限制 / 安全边界
- 不执行 DDL 变更（不创建/删除索引）
- 不修改 SQL 语句
- 不绑定执行计划（不执行 CREATE OUTLINE / ALTER BASELINE 等）
- 不刷新统计信息（不执行 DBMS_STATS.GATHER_*_STATS）
- 不调整系统参数（不执行 ALTER SYSTEM SET）
- 不清除计划缓存（不执行 ALTER SYSTEM FLUSH PLAN CACHE）
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x Oracle 租户，MySQL 租户请使用 `db-oceanbase-plan-tuning-mysql`

---

## 一、推理框架：执行计划调优链

```
用户提出 OceanBase Oracle 租户执行计划调优需求
    |
    v
[1] 环境信息采集
    | 租户信息（名称/模式/状态/资源规格）
    | 计划缓存状态（命中率/淘汰率/总大小/已用大小）
    | 优化器参数（optimizer/parallel/hint 相关）
    | 统计信息状态（过期表/缺失统计信息）
    | Oracle 租户特有对象（PL/SQL/包/序列/同义词）
    v
[2] 问题定位
    | 指定 SQL_ID → 深度执行计划分析（算子链/代价/行数估算）
    | 无指定 SQL_ID → 全租户执行计划健康度扫描
    | 识别问题类型：全表扫描、索引失效、JOIN 乱序、统计信息过时
    | 计划缓存问题：命中率低、淘汰频繁、缓存不足
    | Oracle 租户特有：PL/SQL 对象计划缓存、绑定变量窥探
    v
[3] 根因分析
    | 统计信息过时 → DBMS_STATS 统计信息收集方案
    | 计划缓存污染 → 缓存淘汰策略/缓存大小调整方案
    | 优化器选错计划 → SPM 基线绑定方案
    | 执行计划退化 → 计划演进方案
    | 索引缺失/不合理 → 索引建议
    | 绑定变量数据倾斜 → 自适应游标共享/绑定变量窥探
    v
[4] 方案设计
    | SPM 基线管理方案（创建/绑定/演进）
    | DBMS_STATS 统计信息刷新方案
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
FROM SYS.DBA_OB_TENANTS
WHERE TENANT_NAME = '${tenant_name}';

-- 租户资源规格
SELECT
    t.TENANT_NAME,
    u.ZONE,
    ROUND(u.MAX_CPU, 2) AS max_cpu,
    ROUND(u.MIN_CPU, 2) AS min_cpu,
    ROUND(u.MAX_MEMORY / 1024 / 1024 / 1024, 2) AS max_mem_gb,
    ROUND(u.LOG_DISK_SIZE / 1024 / 1024 / 1024, 2) AS log_disk_gb
FROM SYS.GV$OB_UNITS u
JOIN SYS.DBA_OB_TENANTS t ON u.TENANT_ID = t.TENANT_ID
WHERE t.TENANT_NAME = '${tenant_name}'
ORDER BY u.ZONE;
```

### 2.2 计划缓存整体状态

```sql
-- 计划缓存统计概览（Oracle 租户）
SELECT
    TENANT_NAME,
    DB_NAME,
    PLAN_NUM,
    MEM_USED,
    MEM_HOLD,
    ROUND(MEM_USED / NULLIF(MEM_HOLD, 0) * 100, 2) AS mem_usage_pct,
    ACCESS_COUNT,
    HIT_COUNT,
    ROUND(HIT_COUNT / NULLIF(ACCESS_COUNT, 0) * 100, 2) AS hit_rate_pct,
    MISS_COUNT,
    EVICTION_COUNT
FROM SYS.GV$PLAN_CACHE_STAT
WHERE TENANT_NAME = '${tenant_name}';

-- 计划缓存命中率趋势（按 Schema 统计）
SELECT
    TENANT_NAME,
    DB_NAME,
    PLAN_NUM,
    ROUND(MEM_USED / 1024 / 1024, 2) AS mem_used_mb,
    ROUND(MEM_HOLD / 1024 / 1024, 2) AS mem_hold_mb,
    ROUND(HIT_COUNT / NULLIF(ACCESS_COUNT, 0) * 100, 2) AS hit_rate_pct,
    EVICTION_COUNT
FROM SYS.GV$PLAN_CACHE_STAT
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
FROM SYS.GV$PLAN_CACHE_PLAN_STAT
WHERE TENANT_NAME = '${tenant_name}'
  AND EXECUTIONS > 0
  AND ROWNUM <= 20
ORDER BY avg_elapsed_sec DESC;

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
FROM SYS.GV$PLAN_CACHE_PLAN_STAT
WHERE TENANT_NAME = '${tenant_name}'
  AND EXECUTIONS > 0
  AND ROWNUM <= 20
ORDER BY avg_cpu_sec DESC;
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
FROM SYS.GV$PLAN_CACHE_PLAN_EXPLAIN
WHERE TENANT_NAME = '${tenant_name}'
  AND PLAN_ID IN (
      SELECT DISTINCT PLAN_ID
      FROM SYS.GV$PLAN_CACHE_PLAN_STAT
      WHERE SQL_ID = '${sql_id}'
        AND TENANT_NAME = '${tenant_name}'
  )
ORDER BY PLAN_ID, DEPTH;

-- 获取指定 SQL_ID 的完整 SQL 文本与执行统计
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
FROM SYS.GV$PLAN_CACHE_PLAN_STAT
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
FROM SYS.GV$PLAN_CACHE_PLAN_STAT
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
FROM SYS.DBA_SQL_PLAN_BASELINES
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
FROM SYS.DBA_SQL_PLAN_BASELINES
WHERE TENANT_NAME = '${tenant_name}'
  AND PLAN_LINE_ID = 0
  AND ROWNUM <= 50
ORDER BY CREATED DESC;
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
FROM SYS.DBA_OUTLINES
WHERE TENANT_NAME = '${tenant_name}'
  AND ROWNUM <= 50
ORDER BY CREATED DESC;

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
FROM SYS.DBA_OUTLINES
WHERE TENANT_NAME = '${tenant_name}'
  AND SQL_ID = '${sql_id}';
```

### 2.7 优化器统计信息（DBMS_STATS）

```sql
-- 统计信息收集历史（Oracle 租户）
SELECT
    TENANT_NAME,
    DATABASE_NAME,
    TABLE_NAME,
    STATUS,
    START_TIME,
    END_TIME,
    ROUND((END_TIME - START_TIME) * 24 * 3600) AS duration_seconds,
    MODIFIED_COUNT,
    RESULT_INFO
FROM SYS.DBA_OB_TABLE_STAT_STALE_INFO
WHERE TENANT_NAME = '${tenant_name}'
  AND ROWNUM <= 50
ORDER BY START_TIME DESC;

-- 统计信息过期表（数据变化 > 10%）
SELECT
    OWNER,
    TABLE_NAME,
    NUM_ROWS,
    BLOCKS,
    AVG_ROW_LEN,
    SAMPLE_SIZE,
    LAST_ANALYZED,
    STALE_STATS,
    CASE
        WHEN LAST_ANALYZED IS NULL THEN 'never_collected'
        WHEN STALE_STATS = 'YES' THEN 'stale'
        WHEN LAST_ANALYZED < SYSDATE - 7 THEN 'stale'
        ELSE 'fresh'
    END AS stats_status
FROM SYS.DBA_TAB_STATISTICS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
ORDER BY
    CASE
        WHEN LAST_ANALYZED IS NULL THEN 0
        WHEN STALE_STATS = 'YES' THEN 1
        ELSE 2
    END,
    NUM_ROWS DESC NULLS LAST
  AND ROWNUM <= 50;

-- 直方图信息
SELECT
    OWNER,
    TABLE_NAME,
    COLUMN_NAME,
    HISTOGRAM,
    SAMPLE_SIZE,
    NUM_BUCKETS,
    NUM_NULLS,
    LAST_ANALYZED
FROM SYS.DBA_TAB_COL_STATISTICS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
  AND HISTOGRAM != 'NONE'
  AND ROWNUM <= 50
ORDER BY LAST_ANALYZED DESC NULLS LAST;

-- 分区级统计信息
SELECT
    TABLE_OWNER,
    TABLE_NAME,
    PARTITION_NAME,
    NUM_ROWS,
    BLOCKS,
    AVG_ROW_LEN,
    SAMPLE_SIZE,
    LAST_ANALYZED,
    STALE_STATS
FROM SYS.DBA_TAB_PARTITIONS
WHERE TABLE_OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
  AND STALE_STATS = 'YES'
  AND ROWNUM <= 30
ORDER BY NUM_ROWS DESC NULLS LAST;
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
FROM SYS.GV$OB_PARAMETERS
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
FROM SYS.GV$OB_PARAMETERS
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
-- 全表扫描 SQL 检测（来自 sql_audit，Oracle 租户）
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
FROM SYS.GV$OB_SQL_AUDIT
WHERE TENANT_NAME = '${tenant_name}'
  AND REQUEST_TIME >= SYSDATE - 1/24
  AND AVG_SSSTORE_READ_ROW_COUNT > 10000
  AND AVG_RETURN_ROWS < 1000
  AND ROWNUM <= 20
ORDER BY avg_elapsed_sec DESC;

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
FROM SYS.GV$PLAN_CACHE_PLAN_STAT
WHERE TENANT_NAME = '${tenant_name}'
  AND EXECUTIONS > 100
  AND HIT_COUNT / NULLIF(EXECUTIONS, 0) < 0.9
  AND ROWNUM <= 20
ORDER BY avg_elapsed_sec DESC;
```

### 2.10 Oracle 租户特有对象统计

```sql
-- PL/SQL 对象执行计划缓存
SELECT
    OWNER,
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS
FROM SYS.DBA_OBJECTS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
  AND OBJECT_TYPE IN ('PACKAGE', 'PACKAGE BODY', 'PROCEDURE', 'FUNCTION', 'TRIGGER', 'TYPE', 'TYPE BODY')
  AND STATUS = 'INVALID'
ORDER BY OWNER, OBJECT_TYPE, OBJECT_NAME;

-- 序列值统计（对大表主键序列的影响）
SELECT
    SEQUENCE_OWNER,
    SEQUENCE_NAME,
    MIN_VALUE,
    MAX_VALUE,
    INCREMENT_BY,
    LAST_NUMBER,
    CACHE_SIZE
FROM SYS.DBA_SEQUENCES
WHERE SEQUENCE_OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
ORDER BY SEQUENCE_OWNER, SEQUENCE_NAME;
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
| HASH JOIN | 哈希连接 | 内存不足溢出到磁盘 | 增大 PGA 内存 |
| MERGE JOIN | 归并连接 | 排序开销大 | 利用索引避免排序 |
| SORT | 排序 | 内存排序/磁盘排序 | 添加索引消除排序 |
| SUBPLAN FILTER | 子查询过滤 | 子查询执行次数多 | 改写为 JOIN |
| EXCHANGE | 数据重分布 | 跨节点传输开销大 | 调整分区策略 |
| WINDOW FUNCTION | 窗口函数 | 全量数据排序 | 分区裁剪、限制窗口范围 |
| PX COORDINATOR | 并行协调器 | 并行度设置不合理 | 调整 parallel 参数 |
| VIEW | 视图展开 | 复杂视图导致多层嵌套 | 简化视图逻辑 |

### 3.2 执行计划分析要点

```text
1. 查看执行计划开销（COST）：COST 越高表示估算代价越大
2. 确认算子类型：TABLE SCAN 表示全表扫描，TABLE GET 表示索引查找
3. 检查行数估算（ROWS）：与实际返回行数偏差大 = 统计信息过时
4. 追踪数据流向：从最内侧算子到最外侧算子逐层分析
5. 检查 FILTER 位置：过滤条件是否尽早应用（谓词下推）
6. 分析 JOIN 顺序：小表驱动大表，内表有索引
7. 确认分布式执行：EXCHANGE 算子检查跨节点传输
8. Oracle 租户特有：检查 PX 并行执行是否符合预期
```

### 3.3 EXPLAIN PLAN 获取执行计划

```sql
-- 获取当前执行计划（不实际执行）
EXPLAIN PLAN FOR
SELECT /*+ ... */ ...;

-- 查看 EXPLAIN PLAN 结果
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

-- 获取格式化输出（高级）
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(format => 'ALL +OUTLINE'));

-- 获取实际执行统计信息
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(sql_id => '${sql_id}', format => 'ALLSTATS LAST'));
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
FROM SYS.DBA_SQL_PLAN_BASELINES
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
FROM SYS.DBA_SQL_PLAN_BASELINES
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
FROM SYS.DBA_SQL_PLAN_BASELINES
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
FROM SYS.GV$OB_PARAMETERS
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
-- 创建 Outline（绑定执行计划，Oracle 租户）
-- 通过 EXPLAIN PLAN 获取 Outline Data，然后创建 Outline 绑定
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
| 适用场景 | 紧急修复计划走偏 | 长期计划稳定性管理 |
| Oracle 兼容性 | 完全兼容 Oracle 语法 | 完全兼容 Oracle 语法 |
| 管理复杂度 | 需要深入了解 Hint 语法 | 自动化程度高 |
| 推荐使用 | 紧急修复计划走偏 | 长期计划稳定性管理 |

---

## 六、优化器统计信息管理（DBMS_STATS）

### 6.1 DBMS_STATS 统计信息收集策略

```sql
-- 收集 Schema 统计信息（Oracle 租户，推荐方式）
-- EXEC DBMS_STATS.GATHER_SCHEMA_STATS(
--     ownname          => '${schema_name}',
--     estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
--     method_opt       => 'FOR ALL COLUMNS SIZE AUTO',
--     degree           => 4,
--     cascade          => TRUE,
--     options          => 'GATHER'
-- );

-- 收集单表统计信息
-- EXEC DBMS_STATS.GATHER_TABLE_STATS(
--     ownname          => '${schema_name}',
--     tabname          => '${table_name}',
--     estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
--     method_opt       => 'FOR ALL COLUMNS SIZE AUTO',
--     degree           => 4,
--     cascade          => TRUE
-- );

-- 收集分区统计信息（增量统计）
-- EXEC DBMS_STATS.GATHER_TABLE_STATS(
--     ownname          => '${schema_name}',
--     tabname          => '${table_name}',
--     partname         => '${partition_name}',
--     granularity      => 'PARTITION',
--     estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
--     degree           => 4
-- );

-- 查看统计信息收集参数
SELECT
    TENANT_NAME,
    NAME,
    VALUE
FROM SYS.GV$OB_PARAMETERS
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
-- 统计信息过期表（Oracle 租户，数据变化 > 10%）
SELECT
    OWNER,
    TABLE_NAME,
    NUM_ROWS,
    BLOCKS,
    SAMPLE_SIZE,
    LAST_ANALYZED,
    STALE_STATS,
    CASE
        WHEN LAST_ANALYZED IS NULL THEN 'NO_STATS'
        WHEN STALE_STATS = 'YES' THEN 'STALE'
        ELSE 'OK'
    END AS stats_status
FROM SYS.DBA_TAB_STATISTICS
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
ORDER BY
    CASE
        WHEN LAST_ANALYZED IS NULL THEN 0
        WHEN STALE_STATS = 'YES' THEN 1
        ELSE 2
    END,
    NUM_ROWS DESC NULLS LAST
  AND ROWNUM <= 30;

-- 统计信息缺失表
SELECT
    OWNER,
    TABLE_NAME,
    NUM_ROWS,
    LAST_ANALYZED
FROM SYS.DBA_TABLES
WHERE OWNER NOT IN ('SYS', 'SYSTEM', 'OCEANBASE', 'LBACSYS', 'ORAAUDITOR')
  AND (LAST_ANALYZED IS NULL OR LAST_ANALYZED < SYSDATE - 7)
  AND ROWNUM <= 30
ORDER BY LAST_ANALYZED ASC NULLS FIRST;
```

### 6.3 统计信息与执行计划关系

```text
统计信息过时 → 行数估算偏差 → 优化器选错 JOIN 顺序/索引 → 执行计划退化

常见症状：
- 执行计划中 ROWS 估算与实际返回行数相差 10 倍以上
- 全表扫描实际只返回少量数据（索引缺失或统计信息未更新）
- JOIN 顺序不合理（大表驱动小表）
- 计划缓存命中率高但执行慢（使用了缓存的差计划）
- 分区表统计信息未更新，导致分区裁剪失效

Oracle 租户特有注意：
- DBMS_STATS 统计信息收集为 Oracle 租户推荐方式
- 分区表建议使用增量统计（GRANULARITY => 'PARTITION'）
- PL/SQL 包的统计信息影响 SQL 执行计划
- 直方图对倾斜数据列尤为重要（method_opt => 'FOR COLUMNS SIZE AUTO'）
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
FROM SYS.GV$PLAN_CACHE_STAT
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
FROM SYS.GV$PLAN_CACHE_PLAN_STAT
WHERE TENANT_NAME = '${tenant_name}'
  AND EXECUTIONS > 0
  AND HIT_COUNT / NULLIF(EXECUTIONS, 0) < 0.5
  AND ROWNUM <= 20
ORDER BY avg_elapsed_sec DESC;
```

### 7.2 计划缓存优化方案

```text
问题：计划缓存命中率低（< 90%）
根因分析：
  1. 计划缓存大小不足 → 频繁淘汰
  2. SQL 文本不统一 → 硬解析多（缺少绑定变量）
  3. 统计信息频繁变更 → 计划频繁失效
  4. DDL 操作频繁 → 依赖对象变更导致计划失效
  5. Oracle 租户特有：大量 PL/SQL 动态 SQL 导致硬解析

优化方案：
  1. 增大计划缓存：
     -- ALTER SYSTEM SET plan_cache_percentage = 20 TENANT = '${tenant_name}';
  2. 应用层使用绑定变量（避免 SQL 文本拼接）
  3. 减少非必要的 DDL 操作
  4. 使用 SPM 固化优质计划，减少硬解析
  5. PL/SQL 中使用绑定变量替代动态 SQL 拼接
```

---

## 八、Oracle 租户执行计划调优注意事项

| 注意事项 | 说明 | 建议 |
|----------|------|------|
| PL/SQL 对象 | 包/存储过程/函数中的 SQL 也有执行计划 | 关注 INVALID 对象，及时编译 |
| 动态 SQL | PL/SQL 中动态 SQL 导致硬解析频繁 | 使用绑定变量 |
| 分区表 | 分区裁剪失效导致全部分区扫描 | 确保统计信息按分区粒度收集 |
| 序列 | 序列 CACHE 不足导致 IO 争用 | 调整 CACHE 大小 |
| DBLink | 远程 SQL 执行计划不可控 | 尽量将数据拉取到本地处理 |
| 绑定变量窥探 | 数据倾斜导致执行计划不适用所有绑定值 | 使用自适应游标共享 |
| 并行执行 | PX 并行度设置不合理 | 根据资源合理设置 parallel 参数 |
| 同义词 | 同义词解析影响执行计划 | 确认同义词指向正确对象 |

---

## 九、执行计划调优输出模板

```text
# OceanBase Oracle 租户执行计划调优方案

## 1. 环境概况
- 集群：{cluster_name}
- 租户：{tenant_name}（Oracle 模式）
- 计划缓存：{plan_cache_used_mb} MB / {plan_cache_total_mb} MB（使用率 {mem_usage_pct}%）
- 计划缓存命中率：{hit_rate_pct}%
- 计划数：{plan_num}
- 淘汰次数：{eviction_count}
- Schema 数：{schema_count}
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

### 4.1 DBMS_STATS 统计信息刷新方案
| Schema | 表名 | 当前状态 | 建议操作 | 预期效果 |
|--------|------|---------|---------|---------|
| {schema} | {table} | {status} | DBMS_STATS.GATHER_TABLE_STATS | {effect} |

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
| Schema | 表名 | 建议索引 | 索引类型 | 预期效果 |
|--------|------|---------|---------|---------|
| {schema} | {table} | {index_cols} | {index_type} | {effect} |

## 5. Oracle 租户特有注意事项
| 项目 | 处理方式 | 说明 |
|------|---------|------|
| PL/SQL 对象 | {pl_sql_status} | {pl_sql_note} |
| 序列 | {sequence_status} | {sequence_note} |
| DBLink | {dblink_status} | {dblink_note} |
| 分区表 | {partition_status} | {partition_note} |

## 6. 风险提示
- {risk_1}
- {risk_2}

## 7. 执行计划对比（如有多个计划）
| 计划 | PLAN_HASH | 平均耗时 | 行数估算 | 代价 | 状态 |
|------|-----------|---------|---------|------|------|
| {plan_1} | {hash_1} | {time_1} | {rows_1} | {cost_1} | {status_1} |
| {plan_2} | {hash_2} | {time_2} | {rows_2} | {cost_2} | {status_2} |
```

---

## 十、异常处理
- 计划缓存视图不存在时，提示确认版本兼容性（需 OceanBase 4.x Oracle 租户）。
- 租户不存在或非 Oracle 模式时，提示用户确认租户名和模式。
- SQL_ID 查询无结果时，提示确认 SQL_ID 是否正确，或扩大时间范围在 `SYS.GV$OB_SQL_AUDIT` 中查找。
- DBA_SQL_PLAN_BASELINES 视图为空时，提示该租户尚未启用 SPM 或未创建基线。
- 统计信息视图为空时，提示确认 DBMS_STATS 收集功能是否已启用。
- 使用 Oracle 模式视图时注意 `ROWNUM` 限制（Oracle 模式不支持 LIMIT），所有查询已使用 `ROWNUM` 替代。
- PL/SQL 对象状态为 INVALID 时，提示需要重新编译相关对象。
- 本技能仅做只读查询与方案设计，不执行任何 DDL、不创建/修改 Outline、不绑定 Baseline、不调用 DBMS_STATS、不调整参数，单次执行耗时 ≤10s，无第三方依赖、无常驻逻辑。

## 十一、输出格式
- 结构化输出执行计划调优方案，包含：
  - 环境概况（租户信息/计划缓存状态/命中率/Schema 统计）
  - 问题诊断（指定 SQL_ID 深度分析或全租户健康度扫描）
  - 执行计划分析（算子链/代价/行数估算/关键发现）
  - 根因分析（统计信息过时/计划缓存不足/优化器选错计划/索引缺失）
  - 调优方案（DBMS_STATS 统计信息刷新/SPM 基线管理/Outline 绑定/计划缓存优化/索引建议）
  - Oracle 租户特有注意事项（PL/SQL 对象/序列/DBLink/分区表）
  - 风险提示与执行计划对比
- 标注租户模式为 Oracle 租户及评估时间