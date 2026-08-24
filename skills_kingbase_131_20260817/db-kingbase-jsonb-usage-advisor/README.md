# db-kingbase-jsonb-usage-advisor

## 能力简介

判断 Kingbase 中 json 与 jsonb 的取舍，给出 jsonb 建 GIN 索引、键值查询（@>/?/->>）、包含判断、局部更新（||/jsonb_set）与性能优化方案，并提示哪些核心字段不应塞入 JSON，点明与 Oracle/PostgreSQL 差异。

## 适用场景

- 半结构化字段 / 扩展属性建模
- 配置、动态 schema、标签存储设计
- jsonb 查询性能调优与索引选型
- 判断某字段是否该用 JSON

## 触发话术

- "这个扩展字段用 json 还是 jsonb？"
- "Kingbase 里怎么给 jsonb 建索引？"
- "jsonb 怎么查某个键、怎么更新？"
- "哪些字段不该用 jsonb？"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |

## 输出示例

```json
{
  "skill": "db-kingbase-jsonb-usage-advisor",
  "safe": true,
  "result": {
    "field": "ext_attr",
    "recommended": "jsonb",
    "index": "GIN(ext_attr)",
    "query": "ext_attr @> '{\"vip\": true}'"
  }
}
```

## 安全边界

- 仅输出 jsonb 使用方案与查询示例，不连接数据库执行 DDL
- 不建表/改列/建索引、不改表结构、不迁移数据、不重建 GIN 索引

## 禁用场景

- 不执行 CREATE TABLE / ALTER COLUMN TYPE jsonb
- 不创建/重建 GIN 或表达式索引
- 不执行数据写入与更新
- 不处置 TOAST / 大对象

## 版本记录

- v1.0.0 (2026-08-17) 初始版本
