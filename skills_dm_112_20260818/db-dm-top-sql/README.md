# db-dm-top-sql

## 能力简介
达梦TOP SQL排行定位技能。核心能力：基于V$SQLSTAT按ELAPSED_TIME(总耗时)、N_LOGIC_READS(逻辑读)、EXEC_TIME(执行时间)与N_EXEC(执行次数)排序，定位TOP N耗时/高逻辑读/高频SQL，并结合V$SQL_PLAN与SF_GET_STAT_INFO辅助定位根因。适用场景：数据库整体性能巡检、定位消耗资源最多的SQL、容量与热点分析。禁用场景：仅做只读排序与展示，不修改统计数据、不创建索引、不执行任何写操作或DDL/DML。

## 适用场景
- 数据库整体性能巡检
- 定位消耗资源最多的 SQL
- 容量评估与热点 SQL 分析

## 触发话术
- 「列出达梦实例上最耗时的 TOP 20 SQL」
- 「帮我做达梦 TOP SQL 排行，按逻辑读排序，实例地址 host:port」
- 「db-dm-top-sql：按 ELAPSED_TIME / N_LOGIC_READS / EXEC_TIME 定位 TOP N SQL」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-top-sql",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "dimension": "ELAPSED_TIME",
  "top_n": 20,
  "rank": [
    {
      "rank": 1,
      "sql_id": "6A1B...",
      "sql_text": "SELECT ...",
      "n_exec": 320,
      "elapsed_time": 185000000,
      "n_logic_reads": 9800000,
      "avg_elapsed_ms": 578.1,
      "plan_hint": "CSCN 全表扫描，建议复核索引与统计"
    }
  ]
}
```

## 安全边界
只读安全（query）：仅查询动态视图与统计函数（V$SQLSTAT / V$SQL_PLAN / SF_GET_STAT_INFO），不修改任何数据、配置或对象，无业务影响。

## 禁用场景
仅做只读排序与展示，不修改统计数据、不创建索引、不执行任何写操作或DDL/DML。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
