# MySQL 慢查询与 SQL 性能查询 说明文档

## 能力简介
本技能为只读性能筛查技能，定位慢 SQL、解读执行计划、检测全表扫描与索引失效，并给出优化方向建议（不执行任何变更）。

## 适用场景
- 慢查询日志/performance_schema 的 TOP N 筛查与统计分析
- 对指定 SQL 进行 EXPLAIN 执行计划初步分析
- 检测全表扫描和未使用索引的表
- 查看索引使用率与统计信息新鲜度

## 触发话术
- "帮我查一下 MySQL 的慢查询有哪些"
- "分析一下这条 SQL 的执行计划"
- "看看哪些表存在全表扫描"
- "哪些索引一直没被用到"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| sql_text | string | 否 | | 待分析的 SQL 语句（可选，用于 EXPLAIN） |

## 输出示例
```
=== 慢查询 TOP5 ===
1. SELECT * FROM orders WHERE status='pending' AND created_at>'2024-01-01'
   执行次数: 12580  平均耗时: 3.25秒  最大耗时: 12.8秒
   扫描行数: 2,450,000  返回行数: 320

=== EXPLAIN 分析 ===
表: orders  type: ALL (全表扫描)  key: NULL
Extra: Using where; Using filesort
建议: 为 status 和 created_at 创建复合索引（请用 db-mysql-index-design）
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与参考。
- 不执行任何 DDL/DML、不调整配置，全程可追溯、无高危。

## 禁用场景
- 不创建索引（CREATE / ALTER ADD INDEX）
- 不修改 SQL 语句内容
- 不刷新统计信息（ANALYZE TABLE）
- 不调整慢查询日志开关与阈值（SET GLOBAL / SET PERSIST）
- 索引创建请用 db-mysql-index-design，统计刷新请用 db-mysql-stats-refresh

## 版本记录
- v1.0.0（2026-07-24）：整改为只读筛查；移除慢日志开关/阈值等变更段落；safe_level 由 modify 降为 query，tags 由 db-modify 改为 db-query；保留"不建索引/不改 SQL/不刷统计"禁用声明。
