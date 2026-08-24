# db-dm-ddl-simple-modify

## 能力简介
达梦表结构轻量变更评估技能。核心能力：DDL风险评估查询、分区管理查询、索引创建方案评估、VACUUM/ANALYZE方案评估、表膨胀检测。适用场景：评估DDL风险、查询分区适用性、索引添加方案评估、表膨胀检测。禁用场景：不直接执行大表DDL、不执行DROP TABLE/DROP DATABASE。

## 适用场景
评估DDL风险、查询分区适用性、索引添加方案评估、表膨胀检测。

## 触发话术
- 「请对达梦实例执行达梦表结构轻量变更评估技能。核心能力：DDL风险评估查询、分」
- 「帮我做达梦表结构轻量变更评估技能。核心能力：DDL风险评估查询、分，实例地址 host:port」
- 「db-dm-ddl-simple-modify：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-ddl-simple-modify",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不直接执行大表DDL、不执行DROP TABLE/DROP DATABASE。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
