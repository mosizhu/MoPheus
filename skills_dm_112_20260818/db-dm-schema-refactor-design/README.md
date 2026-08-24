# db-dm-schema-refactor-design

## 能力简介
达梦表结构重构方案设计技能。核心能力：字段增减、类型变更、在线DDL评估、Oracle兼容性考量、分区重组与表重组方案设计。适用场景：大表字段冗余治理、类型不精准导致存储浪费、在线DDL工具选型咨询、重构可行性评估。禁用场景：仅产出重构方案与DDL草案，不连接数据库执行任何ALTER或在线DDL。

## 适用场景
大表字段冗余治理、类型不精准导致存储浪费、在线DDL工具选型咨询、重构可行性评估。

## 触发话术
- 「请对达梦实例执行达梦表结构重构方案设计技能。核心能力：字段增减、类型变更、在」
- 「帮我做达梦表结构重构方案设计技能。核心能力：字段增减、类型变更、在，实例地址 host:port」
- 「db-dm-schema-refactor-design：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-schema-refactor-design",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
仅产出重构方案与DDL草案，不连接数据库执行任何ALTER或在线DDL。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
