# db-kingbase-data-dictionary-gen

## 能力简介

Kingbase数据字典自动生成与评审技能。核心能力：基于information_schema与sys_catalog只读元数据自动生成数据字典，涵盖字段含义、类型、约束、默认值、枚举值、索引与主外键关系，并标注潜在问题。

## 适用场景

- 接手存量库梳理字段含义
- 编写数据字典文档
- 上线前元数据评审
- 异构同步字段核对
- 表结构安全评审前置信息收集

## 触发话术

- "帮我处理一下与 data-dictionary-gen 相关的问题"
- "分析/输出 data-dictionary-gen 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-data-dictionary-gen",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 仅读取元数据（information_schema/sys_catalog/sys_stats）
- 不执行任何写操作
- 不修改表结构
- 不导出业务数据行
- 不修改注释信息
- 不创建/删除索引或约束

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
