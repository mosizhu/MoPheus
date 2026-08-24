---
name: "db-oceanbase-audit-sql-oracle"
description: "OceanBase Oracle 租户 SQL 审核技能。核心能力：SQL 规范性审核（语法/格式/命名规范/类型使用/Oracle 特有语法检查）、SQL 性能审核（索引使用/执行计划分析/全表扫描检测/隐式转换/大表 JOIN/HINT 使用）、SQL 安全审核（SQL 注入风险/权限检查/敏感操作检测）、SQL 优化建议（索引建议/改写建议/执行计划优化）。适用场景：Oracle 租户下的 SQL 上线前审核、SQL 质量评估、慢 SQL 深度分析、代码 Review 中的 SQL 检查。功能限制：本技能仅做查询、分析与建议，不执行任何 DDL/DML、不创建索引、不修改 SQL、不调整系统参数、不终止会话。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "OceanBase 实例地址（host:port）"
  - name: "audit_mode"
    type: "string"
    required: false
    default: "full"
    desc: "审核模式：full（全维度）/ standard（规范性）/ performance（性能）/ security（安全）/ sql_text（指定 SQL 文本审核）"
  - name: "sql_text"
    type: "string"
    required: false
    default: ""
    desc: "待审核的 SQL 文本（audit_mode=sql_text 时必填）"
  - name: "time_range_minutes"
    type: "integer"
    required: false
    default: 60
    desc: "SQL 审计分析时间范围（分钟）"
  - name: "top_n"
    type: "integer"
    required: false
    default: 20
    desc: "TOP N SQL 数量"
support_db: oceanbase-4.x-oracle
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-20"
---

# OceanBase Oracle 租户 SQL 审核

本技能为只读 SQL 审核技能，覆盖 SQL 规范性、性能、安全三大维度，对 SQL 进行多维度审核评估，输出结构化审核报告（评级 + 风险项 + 优化建议）。仅适用于 Oracle 租户模式。

---

## 核心能力
- **SQL 规范性审核**：SQL 语法合规性、命名规范、字段类型使用、反模式检测（SELECT *、隐式排序依赖、缺少 WHERE 的 UPDATE/DELETE）、Oracle 特有语法规范
- **SQL 性能审核**：索引使用分析、全表扫描检测、隐式类型转换、大表 JOIN 分析、执行计划评估、HINT 使用合理性、并行度审核
- **SQL 安全审核**：SQL 注入风险、敏感操作检测（DROP/TRUNCATE）、权限合理性、无条件 UPDATE/DELETE 检测
- **SQL 优化建议**：索引建议、SQL 改写建议、执行计划优化方案、分页优化（ROWNUM 分页）、批量操作建议

## 适用场景
- SQL 上线前审核（开发提交 SQL 的合规性与性能检查）
- 代码 Review 中的 SQL 质量评估（Oracle 模式）
- 慢 SQL 深度分析与优化方向定位
- 定期 SQL 质量巡检（从审计日志中筛查问题 SQL）
- SQL 规范培训与反模式识别
- Oracle 迁移到 OceanBase 的 SQL 兼容性审核

## 功能限制 / 安全边界
- 不执行任何 DDL/DML（不创建索引、不修改表结构、不执行 SQL）
- 不修改系统参数（不执行 ALTER SYSTEM SET）
- 不终止会话（不执行 KILL）
- 不刷新统计信息（不执行 DBMS_STATS.GATHER_TABLE_STATS）
- 不清理缓存（不执行 ALTER SYSTEM FLUSH PLAN CACHE）
- 不调用其它 Skill、不自动修复、仅按需手动触发
- 自包含、单一职责
- 仅适用于 Oracle 租户模式，MySQL 租户请使用 `db-oceanbase-audit-sql-mysql`

---

## 一、推理框架：SQL 审核链

```
用户请求 SQL 审核
    |
    v
[1] 确认审核模式与范围
    | 指定 SQL 文本审核 → 跳至 [3]
    | 从审计日志审核 → 执行 [2]
    v
[2] 从 SQL 审计日志提取待审核 SQL
    | SYS.GV$OB_SQL_AUDIT → 按时间范围提取 TOP N SQL
    v
[3] SQL 规范性审核
    | 语法合规性检查、反模式识别、Oracle 特有语法检查
    v
[4] SQL 性能审核
    | 执行计划分析（SYS.GV$PLAN_CACHE_PLAN_EXPLAIN）
    | 全表扫描检测、隐式转换检测、索引使用分析、HINT 审核
    v
[5] SQL 安全审核
    | 注入风险、敏感操作、权限检查
    v
[6] 综合审核评估与优化建议
    | 评级（PASS / WARN / FAIL）+ 风险项 + 优化方向
```

---

## 二、核心审核视图

| 视图 | 用途 | 说明 |
|------|------|------|
| `SYS.GV$OB_SQL_AUDIT` | SQL 审计记录 | 提取历史 SQL 及其执行指标 |
| `SYS.GV$PLAN_CACHE_PLAN_EXPLAIN` | 执行计划 | 分析 SQL 执行计划算子 |
| `SYS.GV$PLAN_CACHE_PLAN_STAT` | 计划缓存统计 | 计划缓存命中率与资源消耗 |
| `SYS.GV$OB_PROCESSLIST` | 会话列表 | 当前执行的 SQL 信息 |

---

## 三、维度一：SQL 规范性审核

### 3.1 从审计日志提取 TOP N SQL（按执行次数）

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 500) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(AVG(EXECUTE_TIME) / 1000000, 3) AS avg_exec_sec,
    ROUND(AVG(AFFECTED_ROWS), 0) AS avg_affected_rows,
    AVG(IS_HIT_PLAN) AS plan_hit_ratio,
    DB_NAME,
    USER_NAME
FROM SYS.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND IS_INNER_SQL = 0
GROUP BY SQL_ID, DB_NAME, USER_NAME
ORDER BY COUNT(*) DESC
  AND ROWNUM <= ${top_n};
```

### 3.2 规范性审核项

审核以下反模式与不规范写法：

| 审核项 | 审核规则 | 风险等级 |
|--------|---------|---------|
| SELECT * | 包含 `SELECT *` 或 `SELECT t.*` | WARN |
| 缺少 WHERE 的 UPDATE/DELETE | UPDATE/DELETE 语句无 WHERE 条件 | FAIL |
| 隐式排序依赖 | 使用 GROUP BY 无 ORDER BY 且依赖默认排序 | WARN |
| ROWNUM 无 ORDER BY | ROWNUM 限制未配合 ORDER BY 使用 | WARN |
| 字段名含关键字 | 使用 Oracle 保留字作为字段名/别名 | WARN |
| 函数包裹索引列 | WHERE 条件中对索引列使用函数（如 `WHERE TRUNC(create_time) = '...'`） | WARN |
| 负向查询 | 使用 `NOT IN`、`!=`、`<>`、`NOT LIKE` 等 | WARN |
| NULL 比较 | 使用 `= NULL` 或 `!= NULL` 而非 `IS NULL` / `IS NOT NULL` | FAIL |
| INSERT 无字段列表 | `INSERT INTO t VALUES(...)` 缺少列名 | WARN |
| 字符串日期比较 | 日期值用字符串而非 DATE 类型比较（如 `WHERE date_col = '2026-01-01'`） | WARN |
| 超大 IN 列表 | IN 列表元素超过 100 个 | WARN |
| 子查询代替 JOIN | 可转为 JOIN 的嵌套子查询 | WARN |
| Oracle 特有：CONNECT BY 无 START WITH | 使用 CONNECT BY 层级查询缺少 START WITH | WARN |
| Oracle 特有：MERGE 无 WHEN MATCHED | MERGE 语句缺少 WHEN MATCHED 子句 | WARN |

### 3.3 SQL 类型分布统计

```sql
SELECT
    CASE
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'SELECT%' THEN 'SELECT'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'INSERT%' THEN 'INSERT'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'UPDATE%' THEN 'UPDATE'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'DELETE%' THEN 'DELETE'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'CREATE%' THEN 'CREATE'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'ALTER%' THEN 'ALTER'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'DROP%' THEN 'DROP'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'TRUNCATE%' THEN 'TRUNCATE'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'MERGE%' THEN 'MERGE'
        ELSE 'OTHER'
    END AS sql_type,
    COUNT(*) AS exec_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec
FROM SYS.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND IS_INNER_SQL = 0
GROUP BY
    CASE
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'SELECT%' THEN 'SELECT'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'INSERT%' THEN 'INSERT'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'UPDATE%' THEN 'UPDATE'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'DELETE%' THEN 'DELETE'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'CREATE%' THEN 'CREATE'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'ALTER%' THEN 'ALTER'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'DROP%' THEN 'DROP'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'TRUNCATE%' THEN 'TRUNCATE'
        WHEN UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'MERGE%' THEN 'MERGE'
        ELSE 'OTHER'
    END
ORDER BY exec_count DESC;
```

---

## 四、维度二：SQL 性能审核

### 4.1 全表扫描 SQL 审核

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    a.SQL_ID,
    SUBSTR(a.QUERY_SQL, 1, 300) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(a.ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(AVG(a.AFFECTED_ROWS), 0) AS avg_affected_rows,
    ROUND(AVG(a.RETURN_ROWS), 0) AS avg_return_rows,
    a.DB_NAME
FROM SYS.GV$OB_SQL_AUDIT a
WHERE a.REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND a.IS_INNER_SQL = 0
  AND EXISTS (
      SELECT 1 FROM SYS.GV$PLAN_CACHE_PLAN_EXPLAIN p
      WHERE p.IP = a.SVR_IP
        AND p.PORT = a.SVR_PORT
        AND p.PLAN_ID = a.PLAN_HASH
        AND p.OPERATOR = 'TABLE SCAN'
  )
GROUP BY a.SQL_ID, a.DB_NAME
ORDER BY AVG(a.ELAPSED_TIME) DESC
  AND ROWNUM <= ${top_n};
```

### 4.2 执行计划分析（指定 SQL_ID）

```sql
SELECT
    OPERATOR,
    NAME AS object_name,
    ROWS,
    COST,
    SUBSTR(FILTER, 1, 200) AS filter_condition,
    SUBSTR(ACCESS, 1, 200) AS access_condition
FROM SYS.GV$PLAN_CACHE_PLAN_EXPLAIN
WHERE IP = (SELECT SVR_IP FROM SYS.GV$OB_SQL_AUDIT WHERE SQL_ID = '${sql_id}' AND ROWNUM <= 1)
  AND PORT = (SELECT SVR_PORT FROM SYS.GV$OB_SQL_AUDIT WHERE SQL_ID = '${sql_id}' AND ROWNUM <= 1)
  AND PLAN_ID = (SELECT PLAN_HASH FROM SYS.GV$OB_SQL_AUDIT WHERE SQL_ID = '${sql_id}' AND ROWNUM <= 1)
ORDER BY ID;
```

### 4.3 计划缓存命中率低的 SQL

```sql
SELECT
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 200) AS sql_preview,
    COUNT(*) AS total_exec,
    SUM(CASE WHEN IS_HIT_PLAN = 1 THEN 1 ELSE 0 END) AS hit_count,
    ROUND(SUM(CASE WHEN IS_HIT_PLAN = 1 THEN 1 ELSE 0 END) / COUNT(*) * 100, 2) AS hit_ratio_pct,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec
FROM SYS.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND IS_INNER_SQL = 0
GROUP BY SQL_ID, QUERY_SQL
HAVING SUM(CASE WHEN IS_HIT_PLAN = 1 THEN 1 ELSE 0 END) / COUNT(*) * 100 < 50
ORDER BY total_exec DESC
  AND ROWNUM <= ${top_n};
```

### 4.4 高耗时 SQL 审核

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 300) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(MAX(ELAPSED_TIME) / 1000000, 3) AS max_elapsed_sec,
    ROUND(AVG(EXECUTE_TIME) / 1000000, 3) AS avg_exec_sec,
    ROUND(AVG(QUEUE_TIME) / 1000000, 3) AS avg_queue_sec,
    ROUND(AVG(GET_PLAN_TIME) / 1000000, 3) AS avg_plan_sec,
    ROUND(AVG(AFFECTED_ROWS), 0) AS avg_affected_rows,
    ROUND(AVG(RETURN_ROWS), 0) AS avg_return_rows,
    DB_NAME,
    USER_NAME
FROM SYS.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND ELAPSED_TIME > 1000000
  AND IS_INNER_SQL = 0
GROUP BY SQL_ID, DB_NAME, USER_NAME
ORDER BY AVG(ELAPSED_TIME) DESC
  AND ROWNUM <= ${top_n};
```

### 4.5 大结果集 SQL 审核（返回行数过多）

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 200) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(RETURN_ROWS), 0) AS avg_return_rows,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec,
    ROUND(AVG(AFFECTED_ROWS), 0) AS avg_affected_rows,
    DB_NAME
FROM SYS.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND IS_INNER_SQL = 0
  AND RETURN_ROWS > 10000
GROUP BY SQL_ID, DB_NAME
ORDER BY AVG(RETURN_ROWS) DESC
  AND ROWNUM <= ${top_n};
```

### 4.6 性能审核项

| 审核项 | 审核规则 | 风险等级 |
|--------|---------|---------|
| 全表扫描 | 执行计划包含 TABLE SCAN 且影响行数 > 1000 | WARN |
| 计划缓存未命中 | 命中率 < 50% 且执行次数 > 100 | WARN |
| 高耗时 | 平均耗时 > 1s | WARN |
| 高耗时 | 平均耗时 > 10s | FAIL |
| 大结果集 | 返回行数 > 10000 | WARN |
| 隐式类型转换 | WHERE 条件中字符串与数值比较（如 `VARCHAR2 = 123`） | WARN |
| 大偏移量 ROWNUM 分页 | ROWNUM 分页嵌套层级 > 3 且数据量 > 10000 | WARN |
| 多表 JOIN 无索引 | JOIN 关联列无可用索引 | WARN |
| 批量单条执行 | 相同 SQL_ID 执行次数 > 1000 且每次影响 1 行 | WARN |
| HINT 滥用 | 使用 PARALLEL hint 但未指定并行度 | WARN |
| CONNECT BY 深度过大 | 层级查询深度 > 10 层 | WARN |

---

## 五、维度三：SQL 安全审核

### 5.1 安全审核项

| 审核项 | 审核规则 | 风险等级 |
|--------|---------|---------|
| DROP 操作 | 包含 DROP TABLE / DROP VIEW / DROP SEQUENCE 等 | FAIL |
| TRUNCATE 操作 | 包含 TRUNCATE TABLE | FAIL |
| 无条件 UPDATE | UPDATE 语句无 WHERE 子句 | FAIL |
| 无条件 DELETE | DELETE 语句无 WHERE 子句 | FAIL |
| ALTER TABLE DROP | ALTER TABLE 包含 DROP COLUMN | WARN |
| SQL 注入风险 | 包含拼接字符串构造的 SQL（如 `||` 拼接动态 SQL） | FAIL |
| 系统表操作 | 操作 `SYS`、`SYSTEM` 等系统 Schema | WARN |
| 敏感字段访问 | 访问包含 PASSWORD/SECRET/TOKEN/KEY 等敏感字段 | WARN |
| GRANT/REVOKE | 包含 GRANT 或 REVOKE 权限操作 | WARN |
| 大事务风险 | 单次 UPDATE/DELETE 影响行数 > 10000 | WARN |
| EXECUTE IMMEDIATE | 动态 SQL 执行（EXECUTE IMMEDIATE） | WARN |
| DBMS_ 包调用 | 调用 DBMS_* 系统包 | WARN |

### 5.2 敏感操作筛查

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 300) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(AFFECTED_ROWS), 0) AS avg_affected_rows,
    DB_NAME,
    USER_NAME,
    MAX(REQUEST_TIME) AS last_exec_time
FROM SYS.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND IS_INNER_SQL = 0
  AND (
      UPPER(QUERY_SQL) LIKE '%DROP TABLE%'
      OR UPPER(QUERY_SQL) LIKE '%DROP VIEW%'
      OR UPPER(QUERY_SQL) LIKE '%TRUNCATE TABLE%'
      OR UPPER(QUERY_SQL) LIKE '%ALTER TABLE%DROP%'
      OR UPPER(QUERY_SQL) LIKE '%GRANT%'
      OR UPPER(QUERY_SQL) LIKE '%REVOKE%'
      OR UPPER(QUERY_SQL) LIKE '%EXECUTE IMMEDIATE%'
      OR UPPER(QUERY_SQL) LIKE '%DBMS_%'
  )
GROUP BY SQL_ID, QUERY_SQL, DB_NAME, USER_NAME
ORDER BY MAX(REQUEST_TIME) DESC
  AND ROWNUM <= ${top_n};
```

### 5.3 无条件写操作筛查

```sql
SELECT /*+ READ_CONSISTENCY(WEAK) */
    SQL_ID,
    SUBSTR(QUERY_SQL, 1, 300) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(AFFECTED_ROWS), 0) AS avg_affected_rows,
    DB_NAME,
    USER_NAME,
    MAX(REQUEST_TIME) AS last_exec_time
FROM SYS.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > SYSDATE - ${time_range_minutes} / 1440
  AND IS_INNER_SQL = 0
  AND (
      UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'UPDATE%'
      OR UPPER(SUBSTR(QUERY_SQL, 1, 20)) LIKE 'DELETE%'
  )
  AND UPPER(QUERY_SQL) NOT LIKE '%WHERE%'
GROUP BY SQL_ID, QUERY_SQL, DB_NAME, USER_NAME
ORDER BY AVG(AFFECTED_ROWS) DESC
  AND ROWNUM <= ${top_n};
```

---

## 六、审核评级标准

### 6.1 单条 SQL 评级

| 评级 | 含义 | 判定标准 |
|------|------|---------|
| PASS | 通过 | 无 FAIL 项，WARN 项 ≤ 2 |
| WARN | 警告 | 无 FAIL 项，WARN 项 > 2；或含 1 个 FAIL 但非严重 |
| FAIL | 不通过 | 含 2 个及以上 FAIL 项；或含严重 FAIL（无 WHERE 写操作、DROP、SQL 注入） |

### 6.2 整体审核评分

```
审核总分 = 100 - FAIL项数 × 20 - WARN项数 × 5
分数范围: 0 ~ 100
≥ 80: 良好
60 ~ 79: 需改进
< 60: 不合格
```

---

## 七、审核报告输出模板

```text
=== OceanBase Oracle 租户 SQL 审核报告 ===
审核时间: YYYY-MM-DD HH:MM:SS
审核模式: {audit_mode}
分析范围: 最近 {time_range_minutes} 分钟
审核 SQL 总数: {total_sql_count}

--- 整体评估 ---
审核总分: {score}/100
整体评级: {PASS / WARN / FAIL}
PASS: {pass_count} 条 | WARN: {warn_count} 条 | FAIL: {fail_count} 条

--- 审核维度汇总 ---
[  ] SQL 规范性: {PASS/WARN/FAIL} (FAIL {n} 项, WARN {n} 项)
[  ] SQL 性能:   {PASS/WARN/FAIL} (FAIL {n} 项, WARN {n} 项)
[  ] SQL 安全:   {PASS/WARN/FAIL} (FAIL {n} 项, WARN {n} 项)

--- FAIL 项详情 ---
| # | SQL_ID | 审核维度 | 审核项 | 风险描述 | SQL 预览 |
|---|--------|---------|--------|---------|---------|
| 1 | a1b2c3d4 | 安全 | 无条件 DELETE | 缺少 WHERE 子句 | DELETE FROM orders |
| 2 | e5f6g7h8 | 性能 | 高耗时 | 平均耗时 15.2s | SELECT * FROM ... |

--- WARN 项详情 ---
| # | SQL_ID | 审核维度 | 审核项 | 风险描述 | 优化建议 |
|---|--------|---------|--------|---------|---------|
| 1 | i9j0k1l2 | 规范性 | SELECT * | 使用通配符查询 | 明确指定所需字段 |
| 2 | m3n4o5p6 | 性能 | 全表扫描 | 执行计划 TABLE SCAN | 为 WHERE 条件列建索引 |

--- TOP 问题 SQL 排行 ---
| 排名 | SQL_ID | 审核分数 | 执行次数 | 平均耗时(s) | 主要问题 |
|------|--------|---------|---------|------------|---------|
| 1 | xxxxx | 35 | 3200 | 8.5 | 全表扫描/无索引/高耗时 |
| 2 | xxxxx | 50 | 1500 | 2.3 | SELECT */隐式转换 |

--- 优化建议汇总 ---
1. 索引建议：
   - 表 XXX 的 YYY 字段建议添加索引（当前全表扫描）
2. SQL 改写建议：
   - SQL_ID xxx: 将 SELECT * 改为指定字段
   - SQL_ID yyy: 将子查询改写为 JOIN
   - SQL_ID zzz: ROWNUM 分页建议改为 FETCH FIRST N ROWS ONLY（Oracle 12c+）
3. 安全加固：
   - 禁止无条件 DELETE 操作，建议增加 WHERE 条件或分批删除
   - 控制 EXECUTE IMMEDIATE 使用，避免 SQL 注入风险
4. 性能优化：
   - SQL_ID www: 大表 JOIN 建议使用 HASH JOIN hint
   - SQL_ID vvv: CONNECT BY 层级查询建议限制深度，避免递归过深
```

---

## 八、SQL 优化建议库

### 8.1 常见反模式及优化方向

| 反模式 | 识别特征 | 优化方向 |
|--------|---------|---------|
| 全表扫描 | TABLE SCAN 算子 | 为 WHERE/JOIN 条件列创建索引 |
| 隐式类型转换 | WHERE VARCHAR2_col = 123 | 统一数据类型，避免隐式转换 |
| ROWNUM 多级嵌套分页 | 多层 ROWNUM 嵌套 | 使用 FETCH FIRST N ROWS ONLY 或 ROW_NUMBER() 窗口函数 |
| SELECT * | 通配符查询 | 明确指定所需字段列表 |
| 函数包裹索引列 | WHERE TRUNC(date_col) = '...' | 改为范围查询 WHERE date_col >= ... AND date_col < ... |
| OR 条件过多 | WHERE a=1 OR a=2 OR ... | 改为 IN 列表或 UNION ALL |
| 大表 JOIN 小表 | 笛卡尔积或缺少 JOIN 条件 | 使用 HASH JOIN hint，确保 JOIN 条件完整 |
| 子查询代替 JOIN | 嵌套 SELECT 在 FROM 之后 | 评估能否改写为 JOIN 提升性能 |
| CONNECT BY 无限制 | 层级查询无深度限制 | 添加 LEVEL <= N 限制递归深度 |
| 批量单条执行 | 相同 SQL 大量执行每次影响 1 行 | 使用 FORALL 批量绑定或 INSERT ALL |
| 未使用绑定变量 | 计划缓存命中率低，SQL 文本相似 | 使用绑定变量（:var）替代字面值 |
| 不合理的 HINT | PARALLEL hint 过度使用 | 评估并行度是否合理，是否适得其反 |

### 8.2 索引建议生成规则

```
1. WHERE 条件中频繁出现的列 → 建议创建索引
2. JOIN 关联列 → 建议创建索引（Oracle 模式建议使用全局索引）
3. ORDER BY / GROUP BY 列 → 评估是否需索引
4. 高选择性的列优先 → 过滤性 > 30% 的列优先建索引
5. 覆盖索引 → 查询字段均在索引中可避免回表
6. Oracle 特有：考虑使用函数索引（如 WHERE 中常用 TRUNC() 的场景）
```

---

## 异常处理
- 单条 SQL 审核失败不影响整体，标记该 SQL 为 `审核异常` 后继续其余 SQL。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- `SYS.GV$OB_SQL_AUDIT` 为空时，提示检查 `enable_sql_audit` 开关状态并确认时间范围。
- `SYS.GV$PLAN_CACHE_PLAN_EXPLAIN` 为空时，提示执行计划不存在（可能已被淘汰或尚未生成）。
- 视图不存在时，提示确认版本兼容性（需 OceanBase 4.x Oracle 租户）。
- 指定 SQL_ID 不存在时，提示 SQL_ID 无效或已过期。
- 本技能仅做只读查询与分析，不执行任何 DDL/DML，单次执行耗时 ≤15s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出 SQL 审核报告，包含：
  - 整体评估（审核总分、评级、各维度汇总）
  - FAIL 项详情（含 SQL_ID、风险描述、SQL 预览）
  - WARN 项详情（含 SQL_ID、风险描述、优化建议）
  - TOP 问题 SQL 排行
  - 优化建议汇总（索引建议、改写建议、安全加固、性能优化）
- 标注租户模式为 Oracle 租户及审核时间范围
- 支持 Markdown 格式输出