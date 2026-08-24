# db-dm-online-ddl-plan

## 能力简介
达梦大表在线DDL方案设计技能。核心能力：针对大表DDL生成在线变更方案——达梦在线DDL能力评估、分区管理方案、在线索引创建（CREATE INDEX ONLINE）、锁分析与限速策略、回滚方案。适用场景：大表加列/改类型/加索引等需在线变更的方案设计。禁用场景：不直接执行任何DDL、不修改表数据、不执行DROP TABLE；仅输出方案与命令步骤，由运维在低峰期执行。

## 适用场景
大表加列/改类型/加索引等需在线变更的方案设计。

## 触发话术
- 「请对达梦实例执行达梦大表在线DDL方案设计技能。核心能力：针对大表DDL生成」
- 「帮我做达梦大表在线DDL方案设计技能。核心能力：针对大表DDL生成，实例地址 host:port」
- 「db-dm-online-ddl-plan：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |
| table_name | string | 是 |  | 目标表名（格式：schema.table） |
| ddl_sql | string | 是 |  | 待执行的DDL语句（如：ALTER TABLE ... ADD COLUMN ...） |

## 输出示例
```json
{
  "skill": "db-dm-online-ddl-plan",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不直接执行任何DDL、不修改表数据、不执行DROP TABLE；仅输出方案与命令步骤，由运维在低峰期执行。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-ops）
