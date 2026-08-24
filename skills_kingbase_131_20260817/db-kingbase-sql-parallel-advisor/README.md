# db-kingbase-sql-parallel-advisor

## 能力简介

Kingbase 并行查询适用性评估技能。核心能力：评估单条 SQL 是否适合并行执行，解读执行计划中的并行算子（Gather / Parallel Seq Scan / Parallel Index Scan / Partial-Finalize Aggregate），检查并行参数（max_parallel_workers_per_gather 等）与并行安全性。

## 适用场景

- 大表全表扫描/大批量聚合希望并行加速
- EXPLAIN 计划里出现 Seq Scan 但无 Gather（并行未生效）
- 并行执行但实际仅启动少量 worker（Workers Launched < Workers Planned）
- 评估 max_parallel_workers_per_gather 等参数合理性

## 触发话术

- "这条大表查询能不能开并行？"
- "为什么执行计划没有 Gather 节点 / 并行没生效？"
- "并行启动了但 worker 数比计划少"
- "帮我评估并行查询适用性 / 并行度配置"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | 端口 |

## 输出示例

```json
{
  "skill": "db-kingbase-sql-parallel-advisor",
  "safe": true,
  "result": "结构化输出（并行适用性结论、并行算子解读、参数现状、未并行根因、并行度建议、Oracle/PG 差异）"
}
```

## 安全边界

- 仅输出分析/建议，不实际执行变更或高危操作，不修改任何 GUC 参数、不创建索引

## 禁用场景

- 不修改实例参数、不创建索引、不执行任何写操作、不赋予超级权限

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
