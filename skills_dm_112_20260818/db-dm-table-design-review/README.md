# db-dm-table-design-review

## 能力简介
达梦单表结构设计评审与建议技能。核心能力：字段类型选型（INT/BIGINT/VARCHAR/CHAR/DECIMAL/NUMBER/DATE/TIMESTAMP/CLOB/BLOB）、范式与反范式取舍、主键策略（SEQUENCE/IDENTITY）、分区策略建议。适用场景：新建表结构评审、存量表性能与存储问题排查、字段类型优化咨询。禁用场景：不连接数据库执行DDL、不修改表结构。

## 适用场景
新建表结构评审、存量表性能与存储问题排查、字段类型优化咨询。

## 触发话术
- 「请对达梦实例执行达梦单表结构设计评审与建议技能。核心能力：字段类型选型（IN」
- 「帮我做达梦单表结构设计评审与建议技能。核心能力：字段类型选型（IN，实例地址 host:port」
- 「db-dm-table-design-review：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-table-design-review",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不连接数据库执行DDL、不修改表结构。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
