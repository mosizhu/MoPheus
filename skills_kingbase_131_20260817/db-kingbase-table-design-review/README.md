# db-kingbase-table-design-review

## 能力简介

Kingbase单表结构设计评审与建议技能。覆盖字段类型选型（INT/BIGINT、VARCHAR/TEXT、NUMERIC、TIMESTAMP、JSONB）、范式与反范式取舍、主键策略（SEQUENCE/UUID/雪花）、索引策略建议。注意Kingbase使用sys_前缀系统视图与Oracle兼容特性。

## 适用场景
- 新建表结构评审
- 存量表性能与存储问题排查
- 字段类型优化咨询
- 索引设计建议
- Oracle迁移到Kingbase的类型适配

## 触发话术

- "帮我处理一下与 table-design-review 相关的问题"
- "分析/输出 table-design-review 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-table-design-review",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 仅产出评审结论与建议草案
- 不连接数据库执行DDL
- 不修改表结构
- Kingbase使用sys_前缀系统视图
- 不执行在线DDL

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
