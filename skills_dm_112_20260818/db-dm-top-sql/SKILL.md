---

name: "db-dm-top-sql"
description: "达梦TOP SQL排行定位技能。核心能力：基于V$SQLSTAT按ELAPSED_TIME(总耗时)、N_LOGIC_READS(逻辑读)、EXEC_TIME(执行时间)与N_EXEC(执行次数)排序，定位TOP N耗时/高逻辑读/高频SQL，并结合V$SQL_PLAN与SF_GET_STAT_INFO辅助定位根因。适用场景：数据库整体性能巡检、定位消耗资源最多的SQL、容量与热点分析。禁用场景：仅做只读排序与展示，不修改统计数据、不创建索引、不执行任何写操作或DDL/DML。"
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
# 达梦数据库 TOP SQL 排行定位

本技能基于 V$SQLSTAT 对实例 SQL 缓存做只读 TOP N 排行，定位耗时最高、逻辑读最高、执行最频繁的 SQL，辅助性能巡检与热点分析。仅采集、展示，不执行任何写操作。

## 核心能力
- 按 ELAPSED_TIME（累计耗时）排序定位 TOP N 慢 SQL
- 按 N_LOGIC_READS（逻辑读）排序定位 TOP N 高 IO SQL
- 按 EXEC_TIME（执行时间）排序定位单次执行偏重 SQL
- 按 N_EXEC（执行次数）排序定位高频 SQL
- 结合 V$SQL_PLAN / SF_GET_STAT_INFO 辅助根因定位（只读）

## 适用场景
- 数据库整体性能巡检
- 定位消耗资源最多的 SQL
- 容量评估与热点 SQL 分析

## 禁用场景
- 仅做只读排序与展示
- 不修改统计数据、不创建/删除索引
- 不执行任何写操作、DDL 或 DML

## 一、TOP N 按累计耗时（ELAPSED_TIME）

```sql
-- 将 20 替换为所需的 N
SELECT SQL_ID,
       SUBSTR(SQL_TEXT, 1, 200)              AS SQL_TEXT,
       N_EXEC,
       ELAPSED_TIME,
       N_LOGIC_READS,
       ROUND(ELAPSED_TIME / NULLIF(N_EXEC,0), 3) AS AVG_ELAPSED_MS
FROM   V$SQLSTAT
ORDER  BY ELAPSED_TIME DESC
FETCH  FIRST 20 ROWS ONLY;
```

## 二、TOP N 按逻辑读（N_LOGIC_READS）

```sql
SELECT SQL_ID,
       SUBSTR(SQL_TEXT, 1, 200)              AS SQL_TEXT,
       N_EXEC,
       N_LOGIC_READS,
       ROUND(N_LOGIC_READS / NULLIF(N_EXEC,0), 2) AS AVG_LIO
FROM   V$SQLSTAT
ORDER  BY N_LOGIC_READS DESC
FETCH  FIRST 20 ROWS ONLY;
```

## 三、TOP N 按单次执行时间（EXEC_TIME）

```sql
SELECT SQL_ID,
       SUBSTR(SQL_TEXT, 1, 200)              AS SQL_TEXT,
       N_EXEC,
       EXEC_TIME,
       ROUND(EXEC_TIME / NULLIF(N_EXEC,0), 3) AS AVG_EXEC_MS
FROM   V$SQLSTAT
ORDER  BY EXEC_TIME DESC
FETCH  FIRST 20 ROWS ONLY;
```

## 四、TOP N 按执行频率（N_EXEC）

```sql
SELECT SQL_ID,
       SUBSTR(SQL_TEXT, 1, 200)              AS SQL_TEXT,
       N_EXEC,
       ELAPSED_TIME,
       N_LOGIC_READS
FROM   V$SQLSTAT
ORDER  BY N_EXEC DESC
FETCH  FIRST 20 ROWS ONLY;
```

## 五、综合排行与计划辅助（只读）

```sql
-- 综合加权排行（耗时 + 逻辑读），用于整体热度排序
SELECT SQL_ID,
       SUBSTR(SQL_TEXT, 1, 200)              AS SQL_TEXT,
       N_EXEC,
       ELAPSED_TIME,
       N_LOGIC_READS,
       RANK() OVER (ORDER BY ELAPSED_TIME DESC) AS RANK_ELAPSED,
       RANK() OVER (ORDER BY N_LOGIC_READS DESC) AS RANK_LIO
FROM   V$SQLSTAT
ORDER  BY (RANK_ELAPSED + RANK_LIO)
FETCH  FIRST 20 ROWS ONLY;

-- 命中 SQL 的执行计划算子（确认是否为全表扫描 CSCN/TSCN）
SELECT p.OPER#, p.OPER_NAME, p.OPER_TYPE
FROM   V$SQL_PLAN p
WHERE  p.SQL_ID = '<SQL_ID>'
ORDER  BY p.OPER#;

-- 命中表统计新鲜度
SELECT SF_GET_STAT_INFO('TABLE', 'SYSDBA', '<TABLE>') FROM DUAL;
```

## 六、TOP SQL 输出模板

```json
{
  "skill": "db-dm-top-sql",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "dimension": "ELAPSED_TIME | N_LOGIC_READS | EXEC_TIME | N_EXEC",
  "top_n": 20,
  "rank": [
    {
      "rank": 1,
      "sql_id": "...",
      "sql_text": "SELECT ...",
      "n_exec": 0,
      "elapsed_time": 0,
      "n_logic_reads": 0,
      "avg_elapsed_ms": 0,
      "plan_hint": "CSCN 全表扫描 / 高逻辑读 / 建议复核索引与统计"
    }
  ]
}
```

## 安全边界
只读安全（query）：仅查询动态视图与统计函数，不修改任何数据、配置或对象，无业务影响。

## 异常处理
- 查询失败返回结构化错误（code/msg），不输出原始堆栈与内部路径。
- V$SQLSTAT 为空（未开启 SQL 统计或实例空闲）时返回空列表并提示。
- FETCH FIRST n ROWS ONLY 不被老版本支持时，可改用 ROWNUM <= n 兼容写法。

## 输出格式
输出：维度说明、TOP N 列表（含排名/SQL_ID/SQL文本/执行次数/耗时/逻辑读/计划提示）、优化下一步建议。
