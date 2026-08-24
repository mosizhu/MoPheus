# db-kingbase-schema-refactor-design

## 能力简介

Kingbase存量表结构重构方案设计技能。核心能力：针对存量表设计重构方案，覆盖字段拆分/合并、类型变更、字段增减、在线DDL工具选型（sys_repack）与执行步骤草案，评估重构对查询与复制的影响。

## 适用场景

- 大表字段冗余治理
- 类型不精准导致存储浪费
- 在线DDL工具选型咨询
- 重构可行性评估
- 字段精简与约束添加

## 触发话术

- "帮我处理一下与 schema-refactor-design 相关的问题"
- "分析/输出 schema-refactor-design 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-schema-refactor-design",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不连接数据库执行ALTER TABLE
- 不执行在线DDL（sys_repack）
- 不执行数据订正（UPDATE/DELETE）
- 不触发实际表重建
- 仅产出重构方案与DDL草案
- 实际执行由 DBA 在维护窗口按方案执行

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
