# db-dm-slow-query-find

## 能力简介
达梦慢查询定位与SQL性能查询技能。核心能力：按耗时/逻辑读/执行次数排序TOP SQL、执行计划分析、全表扫描检测、索引使用率统计、sys_stat_statements分析。适用场景：慢查询筛查、执行计划分析、索引评估。禁用场景：不创建索引、不修改SQL语句、不刷新统计信息。

## 适用场景
慢查询筛查、执行计划分析、索引评估。

## 触发话术
- 「请对达梦实例执行达梦慢查询定位与SQL性能查询技能。核心能力：按耗时/逻辑读」
- 「帮我做达梦慢查询定位与SQL性能查询技能。核心能力：按耗时/逻辑读，实例地址 host:port」
- 「db-dm-slow-query-find：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-slow-query-find",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不创建索引、不修改SQL语句、不刷新统计信息。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
