---
name: "db-mysql-slow-query-find"
description: "MySQL 慢查询简易筛查与基础性能分析技能。核心能力：从 performance_schema / 慢查询日志定位慢 SQL、执行计划（EXPLAIN）基础解读、全表扫描检测、索引使用率与未使用索引查询、统计信息新鲜度查看。适用场景：慢查询 TOP N 筛查、指定 SQL 的执行计划初步分析、识别全表扫描与索引失效、查看索引使用情况。禁用场景：本技能仅做查询与参考，不创建索引、不修改 SQL 语句、不刷新统计信息（ANALYZE TABLE）、不调整慢查询日志开关与阈值；索引创建请用 db-mysql-index-design，统计刷新请用 db-mysql-stats-refresh，慢日志开关请用慢日志开关类技能。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL 实例地址（host:port）"
  - name: "sql_text"
    type: "string"
    required: false
    default: ""
    desc: "待分析的 SQL 语句（可选，用于 EXPLAIN 基础解读）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 慢查询与 SQL 性能查询

本技能为只读性能筛查技能，定位慢 SQL、解读执行计划、检测全表扫描与索引失效，并给出优化方向建议（不执行任何变更）。

---

## 核心能力
- 从 performance_schema / 慢查询日志筛查 TOP N 慢 SQL
- 对给定 SQL 做 EXPLAIN 基础解读
- 全表扫描检测、索引使用率与未使用索引查询
- 统计信息新鲜度查看

## 适用场景
- 慢查询 TOP N 筛查与统计分析
- 对指定 SQL 进行 EXPLAIN 执行计划初步分析
- 检测全表扫描和未使用索引的表
- 查看索引使用率与统计信息新鲜度

## 禁用场景 / 安全边界
- 不创建索引（不执行 CREATE / ALTER ADD INDEX）
- 不修改 SQL 语句内容
- 不刷新统计信息（不执行 ANALYZE TABLE）
- 不调整慢查询日志开关与阈值（不执行 SET GLOBAL / SET PERSIST）
- 不调用其它 Skill、不自动修复、仅按需手动触发

---

## 一、推理框架：性能问题诊断链

```
用户报告查询慢 / CPU 高
    |
    v
[1] 定位慢查询来源
    | performance_schema.events_statements_summary_by_digest
    | 或慢查询日志（mysql.slow_log）
    v
[2] 获取执行计划
    | EXPLAIN / EXPLAIN FORMAT=JSON
    | 分析访问类型（ALL/index/ref/range/eq_ref/const）
    v
[3] 判断优化方向
    | type=ALL     → 全表扫描 → 检查索引/统计信息
    | type=index   → 索引全扫描 → 检查覆盖索引
    | Using filesort → 排序优化
    | Using temporary → 避免临时表
    v
[4] 给出优化建议（参考，不执行）
```

---

## 二、慢查询定位（只读）

```sql
-- 查看慢查询日志配置（仅查看）
SHOW VARIABLES LIKE 'slow_query%';
SHOW VARIABLES LIKE 'long_query_time';

-- 从 performance_schema 查询历史慢查询 TOP N
SELECT DIGEST_TEXT AS query,
       COUNT_STAR AS exec_count,
       ROUND(AVG_TIMER_WAIT/1000000000000, 2) AS avg_time_sec,
       ROUND(MAX_TIMER_WAIT/1000000000000, 2) AS max_time_sec,
       SUM_ROWS_SENT AS total_rows_sent
FROM performance_schema.events_statements_summary_by_digest
ORDER BY AVG_TIMER_WAIT DESC
LIMIT 20;

-- 慢查询日志表（FILE,TABLE 输出时可用）
SELECT * FROM mysql.slow_log ORDER BY start_time DESC LIMIT 20;
```

---

## 三、EXPLAIN 执行计划基础解读

```sql
-- 基本执行计划
EXPLAIN SELECT * FROM orders WHERE user_id = 100;

-- 详细执行计划（JSON 格式，深度解读见 db-mysql-explain-analyze）
EXPLAIN FORMAT=JSON SELECT * FROM orders WHERE user_id = 100;
```

| 字段 | 含义 | 优化提示 |
|------|------|---------|
| type | 访问类型 | ALL=全表扫描（需优化），index=索引全扫描，range=范围扫描，ref=非唯一索引，eq_ref=唯一索引，const=主键/唯一索引 |
| possible_keys | 可能使用的索引 | 为空说明无可用索引 |
| key | 实际使用的索引 | 为 NULL 说明未使用索引 |
| rows | 预估扫描行数 | 越大性能越差 |
| Extra | 额外信息 | Using filesort=需排序优化，Using temporary=需避免临时表，Using index=覆盖索引（好） |

```
访问类型性能排序（优→劣）：
system > const > eq_ref > ref > range > index > ALL
```

---

## 四、索引使用查询（只读）

```sql
-- 索引使用情况
SELECT OBJECT_SCHEMA, OBJECT_NAME, INDEX_NAME,
       COUNT_FETCH, COUNT_INSERT, COUNT_UPDATE, COUNT_DELETE
FROM performance_schema.table_io_waits_summary_by_index_usage
WHERE OBJECT_SCHEMA NOT IN ('mysql','performance_schema','sys')
ORDER BY COUNT_FETCH DESC;

-- 未使用的索引
SELECT OBJECT_SCHEMA, OBJECT_NAME, INDEX_NAME
FROM performance_schema.table_io_waits_summary_by_index_usage
WHERE COUNT_FETCH = 0
  AND OBJECT_SCHEMA NOT IN ('mysql','performance_schema','sys')
ORDER BY OBJECT_SCHEMA, OBJECT_NAME;

-- 全表扫描频率
SELECT OBJECT_SCHEMA, OBJECT_NAME, COUNT_READ,
       SUM_TIMER_WAIT/1000000000000 AS total_wait_sec
FROM performance_schema.table_io_waits_summary_by_table
WHERE OBJECT_SCHEMA NOT IN ('mysql','performance_schema','sys')
ORDER BY COUNT_READ DESC
LIMIT 20;
```

---

## 五、统计信息新鲜度查看（只读）

```sql
-- 查看表索引与统计
SHOW INDEX FROM <table_name>;

-- 查看直方图统计（MySQL 8.0+）
SELECT COLUMN_NAME,
       HISTOGRAM->>'$.data-type'   AS data_type,
       HISTOGRAM->>'$.last-updated' AS last_updated
FROM information_schema.COLUMN_STATISTICS
WHERE SCHEMA_NAME = '<database>' AND TABLE_NAME = '<table>';
```

---

## 六、查询优化最佳实践（参考）

| 问题 | 原因 | 解决方案 |
|------|------|---------|
| 隐式类型转换 | WHERE 中字符串与数字比较 | 确保类型一致 |
| 前导通配符 | LIKE '%xxx' 无法使用索引 | 全文索引或反向索引 |
| 函数作用于列 | WHERE YEAR(created_at)=2024 | 改为范围查询或函数索引 |
| OR 条件 | OR 导致索引失效 | 使用 UNION ALL 替代 |
| 大偏移分页 | LIMIT 100000,10 性能差 | 覆盖索引 + 延迟关联（见 db-mysql-complex-query-optimize） |
| NOT IN | NOT IN 大数据集性能差 | NOT EXISTS 或 LEFT JOIN |
| IN 列表过长 | IN(大量值) 性能下降 | 临时表或 JOIN |

---

## 异常处理
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 本技能仅做只读查询，不执行任何 DDL/DML，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出慢查询 TOP N、执行计划解读、索引使用与全表扫描、统计新鲜度及优化方向建议。
