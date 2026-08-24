---

name: "db-dm-bind-var-check"
description: "达梦绑定变量/硬解析检查技能。核心能力：基于V$SQLSTAT分析硬解析占比(HARD_PARSE_COUNT/PARSE_COUNT、HARD_PARSE_COUNT/N_EXEC)与相似SQL家族，识别未参数化热点SQL，评估CURSOR_SHARING参数，给出绑定变量改造与参数调优建议。适用场景：CPU软解析过高、共享池争用、大量相似SQL刷屏、硬解析风暴定位。禁用场景：仅做只读分析与建议，不修改CURSOR_SHARING等参数、不修改应用SQL、不执行任何写操作或DDL/DML。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 5236
    desc: "达梦实例端口"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦数据库 绑定变量 / 硬解析检查

本技能对达梦实例做只读的绑定变量与硬解析分析，识别未参数化热点 SQL 与硬解析风暴，并评估 CURSOR_SHARING 参数。仅采集、展示与建议，不修改任何参数或应用 SQL。

## 核心能力
- 按硬解析占比（HARD_PARSE_COUNT / PARSE_COUNT、HARD_PARSE_COUNT / N_EXEC）排序定位未参数化热点
- 通过字面量归一化识别"相似 SQL 家族"（同一模板大量变体）
- 评估 CURSOR_SHARING 参数（EXACT / FORCE / SIMILAR）
- 输出绑定变量改造与参数调优建议（只读）

## 适用场景
- CPU 软解析过高、共享池争用
- 大量相似 SQL 刷屏（字面量拼 SQL）
- 硬解析风暴定位与优化

## 禁用场景
- 仅做只读分析与建议
- 不修改 CURSOR_SHARING 等参数、不修改应用 SQL
- 不执行任何写操作、DDL 或 DML

## 一、硬解析占比排行（只读）

```sql
-- 单次执行几乎都触发硬解析 => 未用绑定变量
SELECT SQL_ID,
       SUBSTR(SQL_TEXT, 1, 200)              AS SQL_TEXT,
       N_EXEC,
       PARSE_COUNT,
       HARD_PARSE_COUNT,
       ROUND(HARD_PARSE_COUNT / NULLIF(PARSE_COUNT,0), 3) AS HARD_RATIO_PER_PARSE,
       ROUND(HARD_PARSE_COUNT / NULLIF(N_EXEC,0), 3)     AS HARD_RATIO_PER_EXEC
FROM   V$SQLSTAT
WHERE  PARSE_COUNT > 50
ORDER  BY HARD_RATIO_PER_EXEC DESC
FETCH  FIRST 20 ROWS ONLY;
```

## 二、相似 SQL 家族识别（字面量归一化）

```sql
-- 将字符串字面量替换为占位符后归并，同一模板变体越多=越该参数化
SELECT REGEXP_REPLACE(SQL_TEXT, '''[^'']*''', '?') AS SQL_TEMPLATE,
       COUNT(*)                                       AS SQL_VARIANTS,
       SUM(N_EXEC)                                    AS TOTAL_EXEC,
       SUM(HARD_PARSE_COUNT)                          AS TOTAL_HARD_PARSE,
       ROUND(SUM(HARD_PARSE_COUNT) / NULLIF(SUM(PARSE_COUNT),0), 3) AS HARD_RATIO
FROM   V$SQLSTAT
GROUP  BY REGEXP_REPLACE(SQL_TEXT, '''[^'']*''', '?')
HAVING COUNT(*) > 5
ORDER  BY SQL_VARIANTS DESC
FETCH  FIRST 20 ROWS ONLY;
```

## 三、CURSOR_SHARING 参数评估（只读）

```sql
SELECT NAME, VALUE, SYS_VALUE, FILE_VALUE
FROM   V$PARAMETER
WHERE  NAME = 'CURSOR_SHARING';
-- 取值：EXACT（默认，字面量一致才共享）/ FORCE / SIMILAR
```

## 四、全局硬解析压力概览（只读）

```sql
SELECT COUNT(*)                              AS DISTINCT_SQL,
       SUM(PARSE_COUNT)                      AS TOTAL_PARSE,
       SUM(HARD_PARSE_COUNT)                 AS TOTAL_HARD_PARSE,
       ROUND(SUM(HARD_PARSE_COUNT) / NULLIF(SUM(PARSE_COUNT),0), 3) AS GLOBAL_HARD_RATIO
FROM   V$SQLSTAT;
```

## 五、改造建议要点
1. 应用层使用预编译语句 / 占位符绑定变量（首选，治本）。
2. 避免运行时字符串拼接含字面量的 SQL。
3. 评估 CURSOR_SHARING=FORCE 作为应急（注意：可能改变执行计划，需先在测试环境验证）。
4. 增大共享池（HASH_POOL / DICT_BUF / SHARE_POOL）以缓解硬解析争用（需结合容量规划技能评估）。

## 六、输出模板

```json
{
  "skill": "db-dm-bind-var-check",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "global": {
    "distinct_sql": 0,
    "total_parse": 0,
    "total_hard_parse": 0,
    "global_hard_ratio": 0.0,
    "cursor_sharing": "EXACT"
  },
  "hotspots": [
    {
      "sql_id": "...",
      "sql_text": "SELECT ...",
      "hard_ratio_per_exec": 0.0,
      "verdict": "未使用绑定变量（每次执行均硬解析）",
      "suggestion": "应用层改预编译/占位符；或评估 CURSOR_SHARING=FORCE"
    }
  ],
  "sql_families": [
    {
      "sql_template": "SELECT ... WHERE id = ?",
      "variants": 0,
      "total_hard_parse": 0,
      "verdict": "同一模板 N 个字面量变体，建议参数化"
    }
  ]
}
```

## 安全边界
只读安全（query）：仅查询动态视图与参数视图，不修改任何数据、参数或对象，无业务影响。

## 异常处理
- 查询失败返回结构化错误（code/msg），不输出原始堆栈与内部路径。
- V$SQLSTAT 为空时返回空列表并提示实例可能空闲或 SQL 统计未开启。
- REGEXP_REPLACE 不被老版本支持时，降级为按 SQL_ID 硬解析占比排序定位。

## 输出格式
输出：全局硬解析压力、CURSOR_SHARING 取值、未参数化热点列表（含硬解析占比与建议）、相似 SQL 家族汇总。
