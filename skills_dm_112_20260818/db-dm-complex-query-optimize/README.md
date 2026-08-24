# db-dm-complex-query-optimize

## 能力简介
达梦复杂查询优化建议技能。核心能力：分析函数优化、CONNECT BY层次查询优化、分页优化（ROWNUM vs LIMIT）、GROUP BY优化、子查询优化、JOIN优化建议。适用场景：大偏移分页慢查询、多表JOIN性能差、GROUP BY慢、复杂分析SQL优化。禁用场景：不连接数据库执行、不创建索引、不修改数据。

## 适用场景
大偏移分页慢查询、多表JOIN性能差、GROUP BY慢、复杂分析SQL优化。

## 触发话术
- 「请对达梦实例执行达梦复杂查询优化建议技能。核心能力：分析函数优化、CONNE」
- 「帮我做达梦复杂查询优化建议技能。核心能力：分析函数优化、CONNE，实例地址 host:port」
- 「db-dm-complex-query-optimize：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-complex-query-optimize",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不连接数据库执行、不创建索引、不修改数据。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
