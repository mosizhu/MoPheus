# db-kingbase-sharding-design

## 能力简介

Kingbase分库分表方案设计技能（只读方案）。核心能力：设计Citus/Pgpool-II/plProxy分片方案，覆盖分片键选择（范围/哈希/一致性哈希）、路由规则、跨片查询、扩容迁移路线。

## 适用场景

- 日常运维与故障排查中对应场景的查询/分析与方案输出

## 触发话术

- "帮我处理一下与 sharding-design 相关的问题"
- "分析/输出 sharding-design 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-sharding-design",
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
