# db-kingbase-stats-refresh

## 能力简介

Kingbase统计信息刷新与扩展统计维护技能。核心能力：执行ANALYZE刷新表统计信息、CREATE STATISTICS多列统计、非破坏性操作、可回滚。

## 适用场景

- 优化器因统计信息过期导致选错执行计划时刷新
- 为倾斜列建立MCV直方图提升基数估算
- 为多列WHERE条件建立函数依赖性统计
- 为GROUP BY多列建立NDistinct统计
- 执行计划回归分析后的统计信息修正

## 触发话术

- "帮我处理一下与 stats-refresh 相关的问题"
- "分析/输出 stats-refresh 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-stats-refresh",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不修改表结构
- 不修改数据
- 不重建表
- 不执行 VACUUM FULL
- 不执行 REINDEX（非CONCURRENTLY）
- 不执行 CLUSTER
- 不执行 OPTIMIZE/碎片整理

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
