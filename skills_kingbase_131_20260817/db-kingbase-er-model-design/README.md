# db-kingbase-er-model-design

## 能力简介

Kingbase业务数据建模技能。从业务需求出发完成概念模型、逻辑模型、物理模型三级建模，识别核心实体与实体间关系（1:1/1:N/N:N），输出ER图描述、关系模式与建表DDL草案。注意Kingbase使用sys_前缀系统视图与Oracle兼容特性。

## 适用场景
- 新业务系统上线前的表结构设计
- 业务需求转数据模型
- 数据库Schema评审准备
- 概念模型到物理模型落地
- Oracle迁移到Kingbase的模型适配

## 触发话术

- "帮我处理一下与 er-model-design 相关的问题"
- "分析/输出 er-model-design 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-er-model-design",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 仅产出模型与DDL草案
- 不连接数据库执行建表
- 不执行数据变更
- Kingbase使用sys_前缀系统视图
- 不涉及分库分表路由设计

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
