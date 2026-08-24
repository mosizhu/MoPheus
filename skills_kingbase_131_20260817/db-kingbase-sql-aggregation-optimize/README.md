# db-kingbase-sql-aggregation-optimize

## 能力简介

Kingbase 分组聚合优化建议技能。核心能力：针对 GROUP BY / 聚合函数 / DISTINCT / 窗口函数 的执行计划（HashAggregate / GroupAggregate / MixedAggregate），结合覆盖索引、work_mem、并行聚合给出优化方案。

## 适用场景

- 大表 GROUP BY 统计慢
- HashAggregate 出现外排（Batch / 磁盘）
- DISTINCT 大结果集去重慢
- 多窗口函数重复扫描同一表

## 触发话术

- "大表分组统计很慢，聚合算子怎么优化？"
- "HashAggregate 溢出到磁盘了怎么办？"
- "DISTINCT 去重太慢有办法吗？"
- "多个窗口函数能不能少扫几次表？"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | 端口 |

## 输出示例

```json
{
  "skill": "db-kingbase-sql-aggregation-optimize",
  "safe": true,
  "result": "结构化输出（聚合算子解读、溢出/排序瓶颈、覆盖/部分索引建议、work_mem 建议、窗口函数改写、Oracle/PG 差异）"
}
```

## 安全边界

- 仅输出分析/建议，不实际执行变更或高危操作，不创建索引、不修改参数

## 禁用场景

- 不创建索引、不修改参数、不执行任何写操作、不赋予超级权限

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
