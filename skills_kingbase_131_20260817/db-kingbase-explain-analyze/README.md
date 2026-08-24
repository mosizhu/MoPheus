# db-kingbase-explain-analyze

## 能力简介

Kingbase执行计划深度解读技能。核心能力：对SQL执行EXPLAIN/EXPLAIN ANALYZE并解读，覆盖成本模型（cost/rows）、访问路径（Seq Scan/Index Scan/Bitmap Scan）、连接方法（Nested Loop/Hash Join/Merge Join）、并行执行、实际统计信息（actual time/rows/loops/buffers）。

## 适用场景

- 定位 Seq Scan / 索引失效；解读慢查询执行计划；优化器统计信息偏差导致选错执行计划

## 触发话术

- "定位 Seq Scan / 索引失效"
- "解读慢查询执行计划"
- "优化器统计信息偏差导致选错执行计划"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-explain-analyze",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不执行实际变更、不破坏业务数据、不赋予超级权限

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
