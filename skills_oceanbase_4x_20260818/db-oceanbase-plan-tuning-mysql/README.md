# OceanBase MySQL 租户执行计划调优 说明文档

## 能力简介
本技能为只读查询与执行计划调优方案设计技能，基于 OceanBase 4.x MySQL 租户进行执行计划分析、SQL Plan Baseline（SPM）管理、计划缓存诊断、优化器统计信息管理，产出结构化执行计划调优方案（不执行任何变更操作）。仅适用于 MySQL 租户模式。

## 适用场景
- OceanBase MySQL 租户 SQL 执行计划异常诊断（计划走偏、计划退化）
- SQL 计划回归修复（版本升级后计划变差）
- 统计信息收集与刷新策略制定
- 计划缓存命中率低、缓存淘汰频繁问题排查
- SPM 基线建立与维护（固化优质执行计划）
- 执行计划演进状态查询与方案设计
- 全表扫描、索引失效、JOIN 顺序不合理等执行计划问题排查
- Outline 绑定方案设计
- 多计划对比分析

## 触发话术
- "帮我分析一下 OceanBase MySQL 租户这个 SQL 的执行计划为什么变差了"
- "OceanBase SQL 执行计划走偏了怎么办"
- "帮我看看 OceanBase MySQL 租户的计划缓存命中率"
- "OceanBase 怎么创建 SPM 基线固化执行计划"
- "帮我设计一个统计信息收集方案"
- "OceanBase MySQL 租户执行计划调优"
- "这个 SQL 的执行计划怎么对比"
- "OceanBase 优化器为什么选错了索引"
- "帮我分析一下计划缓存淘汰频繁的原因"
- "OceanBase Outline 怎么绑定执行计划"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 OceanBase 实例地址（host:port） |
| tenant_name | string | 是 | | 目标 MySQL 租户名 |
| sql_id | string | 否 | | 指定 SQL_ID 进行深度执行计划分析（可选，不填则分析当前租户整体计划缓存状态） |
| plan_type | string | 否 | diagnose | 方案类型：diagnose（诊断当前执行计划）/ baseline（SPM 基线管理）/ stats（统计信息管理）/ full（全链路调优方案） |

## 输出示例

```
# OceanBase MySQL 租户执行计划调优方案

## 1. 环境概况
- 集群：obcluster_01
- 租户：ob_mysql_tenant（MySQL 模式）
- 计划缓存：256.80 MB / 512.00 MB（使用率 50.2%）
- 计划缓存命中率：92.5%
- 计划数：1,258
- 淘汰次数：32
- 评估时间：2026-08-20 14:00:00

## 2. 问题诊断

### 2.1 SQL_ID: A1B2C3D4E5F6G7H8
- SQL 文本：SELECT o.*, c.name FROM orders o JOIN customers c ON o.customer_id = c.id WHERE o.status = 'pending' AND o.create_time > '2026-01-01'
- 执行次数：45,820
- 平均耗时：3.25s
- 计划缓存命中率：95%

### 2.2 执行计划分析
| 步骤 | 算子 | 对象名 | 行数估算 | 代价 | 问题 |
|------|------|--------|---------|------|------|
| 1 | TABLE SCAN | orders | 2,450,000 | 45800 | 全表扫描，实际返回 320 行 |
| 2 | TABLE GET | customers | 1 | 2 | 正常 |
| 3 | NESTED-LOOP JOIN | | 320 | 46500 | 驱动表行数过大 |

### 2.3 关键发现
- orders 表在 (status, create_time) 列上缺少复合索引，导致全表扫描
- 统计信息最后更新于 15 天前，orders 表数据变化超过 30%
- 存在 2 个执行计划，当前使用计划（PLAN_HASH=123456）性能较差

## 3. 根因分析
- 问题类型：全表扫描 + 统计信息过时
- 根因：orders 表缺乏 (status, create_time) 复合索引，优化器因统计信息过时估算行数偏大，无法选择正确的执行计划

## 4. 调优方案

### 4.1 统计信息刷新方案
| 表名 | 当前状态 | 建议操作 | 预期效果 |
|------|---------|---------|---------|
| orders | 15 天未更新 | ANALYZE TABLE orders COMPUTE STATISTICS | 行数估算恢复准确 |
| order_items | 7 天未更新 | ANALYZE TABLE order_items COMPUTE STATISTICS | 行数估算恢复准确 |

### 4.2 SPM 基线管理方案
| SQL_ID | 当前计划 | 目标计划 | 操作 | 说明 |
|--------|---------|---------|------|------|
| A1B2C3D4E5F6G7H8 | 123456 | 789012 | LOAD_PLANS_FROM_CURSOR_CACHE | 固化 PLAB_HASH=789012 的优质计划 |

### 4.3 Outline 绑定方案（紧急修复）
| SQL_ID | Outline 名称 | 说明 |
|--------|-------------|------|
| A1B2C3D4E5F6G7H8 | outline_orders_pending | 临时绑定 INDEX(orders idx_orders_status_time) |

### 4.4 计划缓存优化方案
| 优化项 | 当前值 | 建议值 | 说明 |
|--------|--------|--------|------|
| plan_cache_percentage | 10 | 20 | 计划缓存使用率 50% 且有淘汰，建议增大 |

### 4.5 索引建议
| 表名 | 建议索引 | 索引类型 | 预期效果 |
|------|---------|---------|---------|
| orders | (status, create_time) | 复合索引 | 消除全表扫描，预计耗时降至 0.05s 以内 |

## 5. 风险提示
- 创建索引期间可能短暂影响 DML 性能，建议业务低峰期操作
- SPM 固化计划前需确认目标计划性能稳定
- 统计信息收集期间会占用一定系统资源

## 6. 执行计划对比
| 计划 | PLAN_HASH | 平均耗时 | 行数估算 | 代价 | 状态 |
|------|-----------|---------|---------|------|------|
| 当前计划 | 123456 | 3.25s | 2,450,000 | 46500 | 使用中（差） |
| 优质计划 | 789012 | 0.05s | 320 | 120 | 可用（优） |
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与方案设计。
- 不执行任何 DDL 变更（不创建/删除索引）、不修改 SQL 语句、不绑定执行计划（不执行 CREATE OUTLINE / ALTER BASELINE）、不刷新统计信息（不执行 ANALYZE TABLE）、不调整系统参数（不执行 ALTER SYSTEM SET）、不清除计划缓存（不执行 ALTER SYSTEM FLUSH PLAN CACHE）。
- 全程可追溯、无高危。

## 功能限制
- 不执行 DDL 变更（不创建/删除索引）
- 不修改 SQL 语句
- 不绑定执行计划（不执行 CREATE OUTLINE / ALTER BASELINE 等）
- 不刷新统计信息（不执行 ANALYZE TABLE / DBMS_STATS）
- 不调整系统参数（不执行 ALTER SYSTEM SET）
- 不清除计划缓存（不执行 ALTER SYSTEM FLUSH PLAN CACHE）
- 不调用其它 Skill、不自动执行
- 仅适用于 OceanBase 4.x MySQL 租户，Oracle 租户请使用 `db-oceanbase-plan-tuning-oracle`

## 版本兼容性
- 目标端 OceanBase 4.x MySQL 模式
- 视图前缀：`oceanbase.GV$PLAN_CACHE_*` / `oceanbase.GV$OB_SQL_AUDIT` / `oceanbase.DBA_*`
- 统计信息视图：`INFORMATION_SCHEMA.TABLES` / `oceanbase.DBA_OB_TABLE_STAT_STALE_INFO`
- SPM 视图：`oceanbase.DBA_SQL_PLAN_BASELINES`
- Outline 视图：`oceanbase.DBA_OUTLINES`
- 使用 `LIMIT` 进行结果集限制

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x MySQL 租户，支持执行计划诊断、SPM 基线管理、统计信息管理、计划缓存优化、Outline 绑定方案设计。