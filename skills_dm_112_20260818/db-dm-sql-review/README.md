# db-dm-sql-review

## 能力简介
达梦SQL规范审查技能。核心能力：基于V$SQLSTAT与V$SQL_PLAN扫描SQL缓存，识别全表扫描(CSCN/TSCN)、隐式类型转换、函数包裹列、缺失索引、未使用绑定变量等反模式，并结合SF_GET_STAT_INFO与EXPLAIN/ET输出审查清单与优化建议。适用场景：上线前SQL评审、慢SQL根因初筛、批量SQL规范巡检。禁用场景：仅做只读审查与建议，不创建/删除索引、不修改SQL与表结构、不执行任何写操作或DDL/DML。

## 适用场景
- 上线前 SQL 评审 / 批量 SQL 规范巡检
- 慢 SQL 根因初筛
- 识别全表扫描、索引失效、硬解析偏高等反模式

## 触发话术
- 「审查一下达梦实例上有哪些慢 SQL 反模式」
- 「帮我做达梦 SQL 规范审查，实例地址 host:port」
- 「db-dm-sql-review：扫描 SQL 缓存，输出审查清单与优化建议」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-sql-review",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "review_summary": {
    "scanned_sql": 120,
    "full_scan": 8,
    "func_wrap_col": 3,
    "implicit_conv": 2,
    "missing_index": 5,
    "no_bind_var": 4
  },
  "findings": [
    {
      "sql_id": "6A1B...",
      "pattern": "FULL_SCAN",
      "evidence": "V$SQL_PLAN.OPER_NAME=CSCN",
      "suggestion": "为 WHERE 过滤列建立二级索引"
    }
  ]
}
```

## 安全边界
只读安全（query）：仅查询动态视图与统计函数（V$SQLSTAT / V$SQL_PLAN / SF_GET_STAT_INFO / EXPLAIN / ET），不修改任何数据、配置或对象，无业务影响。

## 禁用场景
仅做只读审查与建议，不创建/删除索引、不修改SQL与表结构、不执行任何写操作或DDL/DML。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
