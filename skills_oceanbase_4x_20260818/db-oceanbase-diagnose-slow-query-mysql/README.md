# OceanBase MySQL 租户慢查询日志分析 说明文档

## 能力简介
本技能为只读诊断技能，基于 `oceanbase.gv$ob_sql_audit` 等系统视图定位慢 SQL、解读执行计划、分析耗时构成（排队/解码/计划生成/执行/等待），并产出优化方向建议（不执行任何变更）。仅适用于 MySQL 租户模式。

## 适用场景
- 慢查询 TOP N 筛查与统计分析
- 指定 SQL_ID 的深度诊断（执行计划 + 耗时分解 + 等待事件）
- 识别全表扫描、索引失效、Buffer 表扫描
- 分析分布式执行耗时（远程执行占比、RPC 开销）
- 排查因统计信息过时、计划缓存误选导致的慢查询
- 计划缓存命中率检查

## 触发话术
- "帮我查一下 OceanBase MySQL 租户最近一小时的慢查询 TOP 10"
- "分析一下 OceanBase 这个 SQL_ID 为什么慢"
- "看看 OceanBase 有哪些全表扫描的 SQL"
- "检查一下计划缓存命中率低的 SQL"
- "这个 SQL 的耗时分解是什么样的，排队多还是执行多"
- "OceanBase MySQL 慢查询诊断"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | OceanBase 实例地址（host:port） |
| top_n | integer | 否 | 20 | 慢查询 TOP N 数量 |
| time_range_minutes | integer | 否 | 60 | 分析时间范围（分钟） |
| sql_id | string | 否 | | 指定 SQL_ID 进行深度分析（可选） |

## 输出示例

```
=== OceanBase MySQL 租户慢查询 TOP 5（最近 60 分钟） ===

1. SQL_ID: A1B2C3D4E5F6G7H8
   SQL 预览: SELECT * FROM orders WHERE status='pending' AND create_time > '2024-01-01'
   执行次数: 12580  平均耗时: 3.25s  最大耗时: 12.80s
   耗时分解: 执行 2.80s(86%) | 排队 0.30s(9%) | 计划 0.10s(3%) | 解码 0.05s(2%)
   平均扫描行数: 2,450,000  平均返回行数: 320
   计划缓存命中率: 95%  执行类型: 本地执行

=== 指定 SQL_ID 深度分析: A1B2C3D4E5F6G7H8 ===

完整 SQL:
SELECT * FROM orders WHERE status='pending' AND create_time > '2024-01-01'

执行计划:
| OPERATOR       | NAME         | ROWS       | COST  |
|----------------|--------------|------------|-------|
| TABLE SCAN     | orders       | 2,450,000  | 45800 |
| FILTER         |              | 320        |       |

关键发现:
- TABLE SCAN: orders 表进行了全表扫描，预估扫描 245 万行，实际返回 320 行
- 建议: 为 (status, create_time) 创建复合索引

耗时构成:
| 指标           | 平均值     |
|----------------|-----------|
| 总耗时         | 3.25s     |
| 执行耗时       | 2.80s (86%) |
| 排队时间       | 0.30s (9%)  |
| 计划生成       | 0.10s (3%)  |
| 解码时间       | 0.05s (2%)  |

优化建议:
1. 创建复合索引: CREATE INDEX idx_orders_status_time ON orders(status, create_time)
2. 考虑改写为只查询必要列，避免 SELECT *
3. 统计信息可能过时，建议刷新（由统计信息刷新专项技能负责）
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与参考。
- 不执行任何 DDL/DML、不调整系统参数、不终止会话，全程可追溯、无高危。

## 功能限制
- 不创建索引（CREATE INDEX / ALTER TABLE ADD INDEX）
- 不修改 SQL 语句
- 不刷新统计信息（ANALYZE TABLE）
- 不调整系统参数（ALTER SYSTEM SET）
- 不清除计划缓存（ALTER SYSTEM FLUSH PLAN CACHE）
- 不终止会话（KILL）
- 不调用其它 Skill、不自动修复
- 仅适用于 MySQL 租户模式，Oracle 租户请使用 `db-oceanbase-diagnose-slow-query-oracle`

## 版本兼容性
- 支持 OceanBase 4.x MySQL 租户模式
- 视图前缀：`oceanbase.gv$ob_sql_audit`
- 使用 `LIMIT` 分页，`DATE_SUB(NOW(), ...)` 计算时间范围
- 3.x 版本部分视图名称有差异，不在本技能支持范围内

## 版本记录
- v1.0.0（2026-08-18）：初始版本，基于 OceanBase 4.x MySQL 租户的 gv$ob_sql_audit 视图进行慢查询诊断。