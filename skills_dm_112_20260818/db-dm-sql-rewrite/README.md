# db-dm-sql-rewrite

## 能力简介
达梦SQL审查与重写技能。核心能力：检查SELECT *、隐式类型转换、LIKE前导%、列上函数、缺失WHERE、ROWNUM误用等SQL规范问题，生成优化后的SQL文本。适用场景：开发提交SQL前的合规审查、性能敏感SQL的等价重写建议、索引友好改写。禁用场景：不连接数据库执行、不创建/删除索引、不修改数据。

## 适用场景
开发提交SQL前的合规审查、性能敏感SQL的等价重写建议、索引友好改写。

## 触发话术
- 「请对达梦实例执行达梦SQL审查与重写技能。核心能力：检查SELECT *、隐」
- 「帮我做达梦SQL审查与重写技能。核心能力：检查SELECT *、隐，实例地址 host:port」
- 「db-dm-sql-rewrite：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-sql-rewrite",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不连接数据库执行、不创建/删除索引、不修改数据。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
