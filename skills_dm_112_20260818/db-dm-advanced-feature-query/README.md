# db-dm-advanced-feature-query

## 能力简介
达梦高级特性查询技能。核心能力：Oracle兼容特性、分区策略（范围/哈希/列表）、物化视图、序列、触发器、PL/SQL块、闪回查询、外部表用法参考。适用场景：查询高级SQL写法示例、确认特性版本兼容性、获取分区/物化视图/序列/触发器用法参考。禁用场景：仅做语法展示与只读查询，不执行任何DDL、不执行DML、不进行角色授权。

## 适用场景
查询高级SQL写法示例、确认特性版本兼容性、获取分区/物化视图/序列/触发器用法参考。

## 触发话术
- 「请对达梦实例执行达梦高级特性查询技能。核心能力：Oracle兼容特性、分区策」
- 「帮我做达梦高级特性查询技能。核心能力：Oracle兼容特性、分区策，实例地址 host:port」
- 「db-dm-advanced-feature-query：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-advanced-feature-query",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
仅做语法展示与只读查询，不执行任何DDL、不执行DML、不进行角色授权。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
