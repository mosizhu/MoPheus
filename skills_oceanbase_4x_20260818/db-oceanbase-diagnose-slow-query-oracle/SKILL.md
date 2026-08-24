---
name: "db-oceanbase-diagnose-slow-query-oracle"
description: "OceanBase Oracle 租户慢查询日志分析技能。核心能力：从 GV$OB_SQL_AUDIT 定位慢 SQL、执行计划解读（GV$PLAN_CACHE_PLAN_EXPLAIN）、TOP N 慢查询筛查、执行耗时分解（排队/解码/生成计划/执行）、等待事件分析、SQL 文本溯源。适用场景：Oracle 租户下的慢查询 TOP N 筛查、指定 SQL_ID 深度分析、执行计划耗时诊断、分布式执行耗时分析、全表扫描与索引失效检测。功能限制：本技能仅做查询与参考，不创建索引、不修改 SQL、不刷新统计信息、不调整系统参数、不终止会话。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "OceanBase 实例地址（host:port）"
  - name: "top_n"
    type: "integer"
    required: false
    default: 20
    desc: "慢查询 TOP N 数量"
  - name: "time_range_minutes"
    type: "integer"
    required: false
    default: 60
    desc: "分析时间范围（分钟）"
  - name: "sql_id"
    type: "string"
    required: false
    default: ""
    desc: "指定 SQL_ID 进行深度分析（可选）"
support_db: oceanbase-4.x-oracle
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-18"
---

# OceanBase Oracle 租户慢查询日志分析

本技能为只读诊断技能，基于 `SYS.GV$OB_SQL_AUDIT` 等系统视图定位慢 SQL、解读执行计划并分析耗时构成，产出优化方向建议（不执行任何变更）。仅适用于 Oracle 租户模式。

---

## 核心能力
- 从 `SYS.GV$OB_SQL_AUDIT` 筛查 TOP N 慢 SQL，按执行耗时、CPU 时间等维度排序
- 通过 `SYS.GV$PLAN_CACHE_PLAN_EXPLAIN` 解读执行计划，识别全表扫描（TABLE SCAN）与索引失效
- 执行耗时分解：排队时间、解码时间、计划生成时间、执行时间
- 分布式执行耗时分析（RPC 耗时、跨节点传输）
- 等待事件分析（`GV$SESSION_WAIT` / `GV$OB_SQL_AUDIT` 中 wait 信息）
- SQL 文本溯源（`SYS.GV$SQL` 获取完整 SQL 文本）

## 适用场景
- 慢查询 TOP N 筛查与统计分析
- 指定 SQL_ID 的深度诊断（执行计划 + 耗时分解 + 等待事件）
- 识别全表扫描、索引失效、Buffer 表扫描
- 分析分布式执行耗时（远程执行占比、RPC 开销）
- 排查因统计信息过时、计划缓存误选导致的慢查询
- 计划缓存命中率检查

## 功能限制 / 安全边界
- 不创建索引（不执行 CREATE INDEX）
- 不修改 SQL 语句
- 不刷新统计信息（不执行 DBMS_STATS）
- 不调整系统参数（不执行 ALTER SYSTEM SET）
- 不清除计划缓存（不执行 ALTER SYSTEM FLUSH PLAN CACHE）
- 不终止会话（不执行 ALTER SYSTEM KILL SESSION）
- 不调用其它 Skill、不自动修复、仅按需手动触发
- 仅适用于 Oracle 租户模式，MySQL 租户请使用 `db-oceanbase-diagnose-slow-query-mysql`

---

## 一、推理框架：慢查询诊断链

```
用户报告查询慢 / CPU 高
    |
    v
[1] 定位慢查询来源
    | SYS.GV$OB_SQL_AUDIT 按 ELAPSED_TIME / EXECUTE_TIME 排序
    | 可选：按 tenant_name / db_name / user_name 过滤
    v
[2] 耗时分解
    | QUEUE_TIME（排队）+ DECODE_TIME（解码）+ GET_PLAN_TIME（计划生成）+ EXECUTE_TIME（执行）
    | EXECUTE_TIME 占比高 → 进入执行计划分析
    | QUEUE_TIME 占比高 → 检查并发/资源争用
    | GET_PLAN_TIME 占比高 → 计划生成开销大，检查 plan cache 命中率
    v
[3] 执行计划分析
    | 通过 SYS.GV$PLAN_CACHE_PLAN_EXPLAIN 获取执行计划
    | 识别 TABLE SCAN（全表扫描）、TABLE GET（主键/索引查找）
    | 检查分布式执行（PLAN_TYPE=2）的 RPC 开销
    v
[4] 等待事件分析
    | 关联 GV$SESSION_WAIT 或 sql_audit 中的 wait 信息
    | 识别锁等待、IO 等待、网络等待
    v
[5] 给出优化建议（参考，不执行）
```

---

## 二、核心诊断视图

### 主要视图说明

| 视图 | 用途 | 说明 |
|------|------|------|
| `SYS.GV$OB_SQL_AUDIT` | SQL 审计记录 | 慢查询诊断核心视图，含耗时、等待、分布式信息 |
| `SYS.GV$PLAN_CACHE_PLAN_EXPLAIN` | 执行计划 | 提取计划缓存中的执行计划 |
| `SYS.GV$PLAN_CACHE_PLAN_STAT` | 计划缓存统计 | 计划缓存命中率、计划大小 |
| `SYS.GV$SQL` | SQL 文本 | 获取完整 SQL 文本（sql_audit 中 QUERY_SQL 可能截断） |
| `SYS.GV$SESSION_WAIT` | 等待事件 | 当前会话等待事件详情 |

### 耗时字段说明

| 字段 | 含义 | 单位 |
|------|------|------|
| ELAPSED_TIME | 总耗时（从接收到返回） | 微秒 |
| EXECUTE_TIME | 实际执行耗时 | 微秒 |
| QUEUE_TIME | 排队等待时间 | 微秒 |
| DECODE_TIME | SQL 解码时间 | 微秒 |
| GET_PLAN_TIME | 计划生成时间 | 微秒 |
| NET_WAIT_TIME | 网络等待时间 | 微秒 |
| NET_TIME | 网络传输时间 | 微秒 |
| TOTAL_WAIT_TIME_MICRO | 总等待时间 | 微秒 |
| APPLICATION_WAIT_TIME | 应用等待时间（锁等待等） | 微秒 |
| CONCURRENCY_WAIT_TIME | 并发等待时间 | 微秒 |
| USER_IO_WAIT_TIME | 用户 IO 等待时间 | 微秒 |

---

## 三、慢查询定位（只读）

### 3.1 查看 SQL 审计配置

```sql
-- 查看 SQL 审计开关状态
SELECT NAME, VALUE FROM SYS.GV$OB_PARAMETERS
WHERE NAME LIKE 'enable_sql_audit';

-- 查看审计记录保留策略
SELECT NAME, VALUE FROM SYS.GV$OB_PARAMETERS
WHERE NAME LIKE 'ob_sql_audit_percentage';
```

### 3.2 TOP N 慢查询 — 按总耗时排序

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(MAX(ELAPSED_TIME) / 1000000, 3) AS max_elapsed_sec,
    ROUND(AVG(EXECUTE_TIME) / 1000000, 3) AS avg_exec_sec,
    ROUND(AVG(QUEUE_TIME) / 1000000, 3) AS avg_queue_sec,
    ROUND(AVG(GET_PLAN_TIME) / 1000000, 3) AS avg_plan_sec,
    ROUND(AVG(AFFECTED_ROWS), 0) AS avg_affected_rows,
    ROUND(AVG(RETURN_ROWS), 0) AS avg_return_rows,
    AVG(IS_HIT_PLAN) AS plan_hit_ratio,
    TENANT_NAME,
    DB_NAME,
    USER_NAME
FROM SYS.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND ELAPSED_TIME > 1000000
  AND IS_INNER_SQL = 0
GROUP BY SQL_ID
ORDER BY AVG(ELAPSED_TIME) DESC
  AND ROWNUM <= ${top_n};
```

### 3.3 TOP N 慢查询 — 按 CPU 时间排序

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(SUM(EXECUTE_TIME) / 1000000, 3) AS total_exec_sec,
    ROUND(AVG(EXECUTE_TIME) / 1000000, 3) AS avg_exec_sec,
    TENANT_NAME
FROM SYS.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND IS_INNER_SQL = 0
GROUP BY SQL_ID
ORDER BY SUM(EXECUTE_TIME) DESC
  AND ROWNUM <= ${top_n};
```

---

## 四、指定 SQL_ID 深度分析

### 4.1 获取完整 SQL 文本

```sql
SELECT SQL_ID, SQL_FULLTEXT
FROM SYS.GV$SQL
WHERE SQL_ID = '${sql_id}'
  AND ROWNUM = 1;
```

### 4.2 执行计划解读

```sql
SELECT OPERATOR, NAME, ROWS, COST, PROPERTY
FROM SYS.GV$PLAN_CACHE_PLAN_EXPLAIN
WHERE IP = (
    SELECT SVR_IP FROM SYS.GV$OB_SQL_AUDIT
    WHERE SQL_ID = '${sql_id}' AND ROWNUM = 1
  )
  AND PORT = (
    SELECT SVR_PORT FROM SYS.GV$OB_SQL_AUDIT
    WHERE SQL_ID = '${sql_id}' AND ROWNUM = 1
  )
  AND PLAN_ID = (
    SELECT PLAN_HASH FROM SYS.GV$OB_SQL_AUDIT
    WHERE SQL_ID = '${sql_id}' AND ROWNUM = 1
  );
```

### 4.3 执行计划关键算子解读

| 算子 | 含义 | 优化提示 |
|------|------|---------|
| TABLE SCAN | 全表扫描 | 检查 WHERE 条件是否命中索引，评估创建索引 |
| TABLE GET | 主键/索引查找 | 正常，关注 ROWS 估算是否准确 |
| TABLE SCAN (INDEX) | 索引全扫描 | 比全表扫描好，但仍需关注扫描行数 |
| NESTED-LOOP JOIN | 嵌套循环连接 | 驱动表行数应尽量小 |
| HASH JOIN | 哈希连接 | 大表连接正常，检查内存使用 |
| MERGE JOIN | 合并连接 | 要求两表已排序 |
| SORT | 排序操作 | 检查是否可利用索引消除排序 |
| HASH GROUP BY | 哈希分组 | 检查 GROUP BY 列是否有索引 |
| EXCHANGE IN/OUT | 分布式数据交换 | 检查 PARTITION 方式是否合理 |
| PX COORDINATOR | 并行执行协调器 | 检查并行度是否合理 |
| MATERIAL | 物化临时表 | 评估是否必要 |

### 4.4 耗时构成分析

```sql
SELECT
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_total_sec,
    ROUND(AVG(EXECUTE_TIME) / 1000000, 3) AS avg_exec_sec,
    ROUND(AVG(QUEUE_TIME) / 1000000, 3) AS avg_queue_sec,
    ROUND(AVG(DECODE_TIME) / 1000000, 3) AS avg_decode_sec,
    ROUND(AVG(GET_PLAN_TIME) / 1000000, 3) AS avg_plan_sec,
    ROUND(AVG(NET_WAIT_TIME) / 1000000, 3) AS avg_net_wait_sec,
    ROUND(AVG(NET_TIME) / 1000000, 3) AS avg_net_sec,
    ROUND(AVG(TOTAL_WAIT_TIME_MICRO) / 1000000, 3) AS avg_total_wait_sec,
    ROUND(AVG(APPLICATION_WAIT_TIME) / 1000000, 3) AS avg_app_wait_sec,
    ROUND(AVG(CONCURRENCY_WAIT_TIME) / 1000000, 3) AS avg_concurrency_wait_sec,
    ROUND(AVG(USER_IO_WAIT_TIME) / 1000000, 3) AS avg_io_wait_sec,
    AVG(IS_HIT_PLAN) AS plan_hit_ratio,
    AVG(PLAN_TYPE) AS avg_plan_type
FROM SYS.GV$OB_SQL_AUDIT
WHERE SQL_ID = '${sql_id}'
  AND REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440;
```

### 4.5 分布式执行分析

```sql
SELECT
    PLAN_TYPE,
    CASE PLAN_TYPE
        WHEN 0 THEN '本地执行'
        WHEN 1 THEN '远程执行'
        WHEN 2 THEN '分布式执行'
        WHEN 3 THEN '不确定'
        ELSE '未知'
    END AS plan_type_desc,
    COUNT(*) AS exec_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(AVG(AFFECTED_ROWS), 0) AS avg_affected_rows
FROM SYS.GV$OB_SQL_AUDIT
WHERE SQL_ID = '${sql_id}'
  AND REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
GROUP BY PLAN_TYPE;
```

### 4.6 等待事件分析

```sql
SELECT
    WAIT_CLASS,
    COUNT(*) AS wait_count,
    ROUND(AVG(TOTAL_WAIT_TIME_MICRO) / 1000000, 3) AS avg_wait_sec
FROM SYS.GV$OB_SQL_AUDIT
WHERE SQL_ID = '${sql_id}'
  AND REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND TOTAL_WAIT_TIME_MICRO > 0
GROUP BY WAIT_CLASS
ORDER BY avg_wait_sec DESC;
```

---

## 五、计划缓存命中率检查

```sql
SELECT
    SQL_ID,
    COUNT(*) AS total_exec,
    SUM(CASE WHEN IS_HIT_PLAN = 1 THEN 1 ELSE 0 END) AS hit_count,
    ROUND(SUM(CASE WHEN IS_HIT_PLAN = 1 THEN 1 ELSE 0 END) / COUNT(*) * 100, 2) AS hit_ratio_pct
FROM SYS.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > SYSDATE - 1 / 24
  AND IS_INNER_SQL = 0
GROUP BY SQL_ID
HAVING ROUND(SUM(CASE WHEN IS_HIT_PLAN = 1 THEN 1 ELSE 0 END) / COUNT(*) * 100, 2) < 70
ORDER BY total_exec DESC
  AND ROWNUM <= 20;
```

---

## 六、慢查询常见优化方向（参考）

| 问题特征 | 可能原因 | 排查/优化方向 |
|----------|---------|--------------|
| EXECUTE_TIME 占比高 | 执行本身慢 | 检查执行计划 → TABLE SCAN/索引失效 → 评估建索引 |
| QUEUE_TIME 占比高 | 资源争用 | 检查并发量、CPU 使用率、租户资源规格 |
| GET_PLAN_TIME 占比高 | 硬解析频繁 | 检查 plan cache 命中率、是否使用绑定变量 |
| NET_WAIT_TIME 高 | 网络延迟 | 检查节点间网络延迟、跨机房访问 |
| APPLICATION_WAIT_TIME 高 | 锁等待 | 检查行锁冲突、事务未提交 |
| PLAN_TYPE=2（分布式） | 分布式执行开销 | 检查表分区方式、是否可优化为本地执行 |
| 执行计划 TABLE SCAN | 全表扫描 | 检查 WHERE 条件列是否有索引 |
| 计划缓存命中率低 | SQL 无法复用 | 检查是否使用绑定变量、SQL 是否带常量 |
| ROWS 估算偏差大 | 统计信息过时 | 建议刷新统计信息（由专项技能负责） |
| RETURN_ROWS 远大于 AFFECTED_ROWS | 大结果集返回 | 评估前端分页、减少返回列 |

---

## 异常处理
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- `GV$OB_SQL_AUDIT` 为空时，提示检查 `enable_sql_audit` 开关状态。
- 视图不存在时，提示确认版本兼容性（需 OceanBase 4.x Oracle 租户）。
- 本技能仅做只读查询，不执行任何 DDL/DML，单次执行耗时 ≤5s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出慢查询 TOP N 列表（SQL_ID、SQL 预览、执行次数、平均/最大耗时、耗时分解）
- 指定 SQL_ID 的分析输出：完整 SQL 文本、执行计划解读、耗时构成、等待事件、优化建议
- 标注租户模式为 Oracle 租户及分析时间范围