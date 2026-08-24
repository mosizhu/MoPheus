---

name: "db-dm-sql-review"
description: "达梦SQL规范审查技能。核心能力：基于V$SQLSTAT与V$SQL_PLAN扫描SQL缓存，识别全表扫描(CSCN/TSCN)、隐式类型转换、函数包裹列、缺失索引、未使用绑定变量等反模式，并结合SF_GET_STAT_INFO与EXPLAIN/ET输出审查清单与优化建议。适用场景：上线前SQL评审、慢SQL根因初筛、批量SQL规范巡检。禁用场景：仅做只读审查与建议，不创建/删除索引、不修改SQL与表结构、不执行任何写操作或DDL/DML。"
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
# 达梦数据库 SQL 规范审查

本技能对达梦实例 SQL 缓存执行只读规范审查，识别常见反模式并产出审查清单与优化建议。仅采集、展示与建议，不执行任何写操作。

## 核心能力
- 基于 V$SQLSTAT / V$SQL_PLAN 扫描 SQL 缓存，识别全表扫描、隐式转换、函数包裹列、缺失索引、未用绑定变量等反模式
- 结合 SF_GET_STAT_INFO 核对统计信息新鲜度
- 结合 EXPLAIN / ET 复核单条 SQL 执行计划
- 输出结构化审查清单与优化建议（只读）

## 适用场景
- 上线前 SQL 评审 / 批量 SQL 规范巡检
- 慢 SQL 根因初筛
- 识别劣质 SQL 反模式（全表扫描、索引失效、硬解析偏高）

## 禁用场景
- 仅做只读审查与建议
- 不创建/删除索引、不修改 SQL 与表结构
- 不执行任何写操作、DDL 或 DML

## 一、采集：SQL 缓存现状（只读）

```sql
-- 1) 全表扫描识别（CSCN=聚集索引全扫；TSCN=普通表扫描）
SELECT s.SQL_ID,
       SUBSTR(s.SQL_TEXT, 1, 200)            AS SQL_TEXT,
       s.N_EXEC,
       s.N_LOGIC_READS,
       p.OPER_NAME
FROM   V$SQLSTAT s
JOIN   V$SQL_PLAN p ON s.SQL_ID = p.SQL_ID
WHERE  (p.OPER_NAME LIKE '%CSCN%' OR p.OPER_NAME LIKE '%TSCN%')
  AND  s.LAST_LOAD_TIME >= SYSDATE - 1
ORDER  BY s.N_LOGIC_READS DESC;

-- 2) 高逻辑读 SQL（疑似缺失索引/扫描放大）
SELECT SQL_ID,
       SUBSTR(SQL_TEXT, 1, 200)             AS SQL_TEXT,
       N_EXEC,
       N_LOGIC_READS,
       ROUND(N_LOGIC_READS / NULLIF(N_EXEC,0), 2) AS AVG_LIO
FROM   V$SQLSTAT
WHERE  N_LOGIC_READS > 100000
ORDER  BY N_LOGIC_READS DESC;
```

## 二、反模式识别模板（只读）

```sql
-- 3) 函数包裹列（WHERE 中对列套函数 -> 索引失效）
--    命中后需结合 EXPLAIN 确认是否丢失 SSEK/SSEK 索引定位
SELECT SQL_ID, SQL_TEXT
FROM   V$SQLSTAT
WHERE  REGEXP_LIKE(SQL_TEXT,
       '\b(TO_CHAR|TO_DATE|UPPER|LOWER|TRUNC|SUBSTR|NVL|CAST)\s*\(\s*[A-Z_][A-Z0-9_]*\s*\)', 'i')
  AND  REGEXP_LIKE(SQL_TEXT, 'WHERE', 'i');

-- 4) 隐式类型转换（列=纯数字字面量，疑似字符列与数字比较 -> 索引失效）
--    为启发式标记，需经 EXPLAIN/ET 确认
SELECT SQL_ID, SQL_TEXT
FROM   V$SQLSTAT
WHERE  REGEXP_LIKE(SQL_TEXT, '[A-Z_][A-Z0-9_]*\s*=\s*[0-9]+', 'i');

-- 5) 未使用绑定变量（硬解析占比偏高）
SELECT SQL_ID,
       SUBSTR(SQL_TEXT, 1, 200)             AS SQL_TEXT,
       N_EXEC,
       PARSE_COUNT,
       HARD_PARSE_COUNT,
       ROUND(HARD_PARSE_COUNT / NULLIF(PARSE_COUNT,0), 3) AS HARD_PARSE_RATIO
FROM   V$SQLSTAT
WHERE  PARSE_COUNT > 10
ORDER  BY HARD_PARSE_RATIO DESC;
```

## 三、统计信息核对（只读）

```sql
-- 表级统计信息（含 NDV / NULL_CNT / ROW_CNT / HISTOGRAM 等）
SELECT SF_GET_STAT_INFO('TABLE', 'SYSDBA', 'ORDERS') FROM DUAL;

-- 列级统计信息
SELECT SF_GET_STAT_INFO('COLUMN', 'SYSDBA', 'ORDERS', 'STATUS') FROM DUAL;

-- 统计新鲜度（LAST_ANALYZED 为空=缺失统计）
SELECT OWNER, TABLE_NAME, LAST_ANALYZED
FROM   ALL_TABLES
WHERE  OWNER = 'SYSDBA'
  AND  LAST_ANALYZED IS NULL;
```

## 四、执行计划复核（只读）

```sql
-- 逻辑计划
EXPLAIN <sql>;

-- 详细计划（含代价与操作符）
EXPLAIN FOR <sql>;

-- 真实资源消耗（执行时间/CPU/读页数/命中率）
ET(<sql>);
```

## 五、审查清单输出模板

```json
{
  "skill": "db-dm-sql-review",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "review_summary": {
    "scanned_sql": 0,
    "full_scan": 0,
    "func_wrap_col": 0,
    "implicit_conv": 0,
    "missing_index": 0,
    "no_bind_var": 0
  },
  "findings": [
    {
      "sql_id": "...",
      "pattern": "FULL_SCAN | FUNC_WRAP_COL | IMPLICIT_CONV | MISSING_INDEX | NO_BIND_VAR",
      "evidence": "V$SQL_PLAN.OPER_NAME=CSCN / SF_GET_STAT_INFO 缺失 ...",
      "suggestion": "为 WHERE 列建索引 / 改用绑定变量 / 收集统计信息 ..."
    }
  ]
}
```

## 安全边界
只读安全（query）：仅查询动态视图与统计函数，不修改任何数据、配置或对象，无业务影响。

## 异常处理
- 查询失败返回结构化错误（code/msg），不输出原始堆栈与内部路径。
- SQL 缓存为空（V$SQLSTAT 无记录）时返回空列表并提示实例可能处于空闲或统计未开启。
- REGEXP_LIKE / SF_GET_STAT_INFO 不被支持的老版本需降级为人工 EXPLAIN 复核。

## 输出格式
输出：审查总览计数、各反模式命中明细（SQL_ID + 证据 + 建议）、统计信息核对结论。
