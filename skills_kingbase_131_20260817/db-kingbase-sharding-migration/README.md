# db-kingbase-sharding-migration

## 能力简介

Kingbase单库到分库分批迁移方案设计技能（只读方案）。核心能力：设计从单库到Citus分片集群的分批迁移方案，覆盖双写过渡、灰度切换、全量+增量数据校验、一致性比对与回滚预案，明确迁移批次划分与停写窗口。

## 适用场景

- 日常运维与故障排查中对应场景的查询/分析与方案输出

## 触发话术

- "帮我处理一下与 sharding-migration 相关的问题"
- "分析/输出 sharding-migration 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-sharding-migration",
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
