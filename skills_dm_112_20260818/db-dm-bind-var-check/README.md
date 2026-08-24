# db-dm-bind-var-check

## 能力简介
达梦绑定变量/硬解析检查技能。核心能力：基于V$SQLSTAT分析硬解析占比(HARD_PARSE_COUNT/PARSE_COUNT、HARD_PARSE_COUNT/N_EXEC)与相似SQL家族，识别未参数化热点SQL，评估CURSOR_SHARING参数，给出绑定变量改造与参数调优建议。适用场景：CPU软解析过高、共享池争用、大量相似SQL刷屏、硬解析风暴定位。禁用场景：仅做只读分析与建议，不修改CURSOR_SHARING等参数、不修改应用SQL、不执行任何写操作或DDL/DML。

## 适用场景
- CPU 软解析过高、共享池争用
- 大量相似 SQL 刷屏（字面量拼 SQL）
- 硬解析风暴定位与优化

## 触发话术
- 「达梦实例上硬解析是不是太高了，帮我查下」
- 「帮我做达梦绑定变量检查，实例地址 host:port」
- 「db-dm-bind-var-check：分析未参数化热点 SQL 与 CURSOR_SHARING 参数」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-bind-var-check",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "global": {
    "distinct_sql": 640,
    "total_parse": 98000,
    "total_hard_parse": 71000,
    "global_hard_ratio": 0.724,
    "cursor_sharing": "EXACT"
  },
  "hotspots": [
    {
      "sql_id": "9C2D...",
      "sql_text": "SELECT ... WHERE id = 12345",
      "hard_ratio_per_exec": 0.99,
      "verdict": "未使用绑定变量（每次执行均硬解析）",
      "suggestion": "应用层改预编译/占位符；或评估 CURSOR_SHARING=FORCE"
    }
  ]
}
```

## 安全边界
只读安全（query）：仅查询动态视图与参数视图（V$SQLSTAT / V$PARAMETER），不修改任何数据、参数或对象，无业务影响。

## 禁用场景
仅做只读分析与建议，不修改CURSOR_SHARING等参数、不修改应用SQL、不执行任何写操作或DDL/DML。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
