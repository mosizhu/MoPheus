# OceanBase Oracle 租户执行计划调优 说明文档

## 能力简介
本技能为只读查询与执行计划调优方案设计技能，基于 OceanBase 4.x Oracle 租户进行执行计划分析、SQL Plan Baseline（SPM）管理、计划缓存诊断、优化器统计信息管理（DBMS_STATS），产出结构化执行计划调优方案（不执行任何变更操作）。仅适用于 Oracle 租户模式。

## 适用场景
- OceanBase Oracle 租户 SQL 执行计划异常诊断（计划走偏、计划退化）
- SQL 计划回归修复（版本升级后计划变差）
- 统计信息收集与刷新策略制定（DBMS_STATS 管理）
- 计划缓存命中率低、缓存淘汰频繁问题排查
- SPM 基线建立与维护（固化优质执行计划）
- 执行计划演进状态查询与方案设计
- 全表扫描、索引失效、JOIN 顺序不合理等执行计划问题排查
- Oracle 租户特有对象（包/存储过程/函数/序列）的执行计划问题
- DBMS_STATS 高级统计信息管理（分区级统计、增量统计、并发统计）
- PL/SQL 动态 SQL 执行计划优化

## 触发话术
- "帮我分析一下 OceanBase Oracle 租户这个 SQL 的执行计划为什么变差了"
- "OceanBase Oracle 租户执行计划走偏了怎么办"
- "帮我看看 OceanBase Oracle 租户的计划缓存命中率"
- "OceanBase Oracle 租户怎么创建 SPM 基线固化执行计划"
- "帮我设计一个 Oracle 租户的统计信息收集方案"
- "OceanBase Oracle 租户执行计划调优"
- "这个 SQL 的执行计划怎么对比"
- "OceanBase Oracle 租户优化器为什么选错了索引"
- "帮我分析一下计划缓存淘汰频繁的原因"
- "OceanBase Oracle 租户 Outline 怎么绑定执行计划"
- "Oracle 租户 DBMS_STATS 怎么收集统计信息"
- "PL/SQL 包的 SQL 执行计划怎么分析"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 OceanBase 实例地址（host:port） |
| tenant_name | string | 是 | | 目标 Oracle 租户名 |
| sql_id | string | 否 | | 指定 SQL_ID 进行深度执行计划分析（可选，不填则分析当前租户整体计划缓存状态） |
| plan_type | string | 否 | diagnose | 方案类型：diagnose（诊断当前执行计划）/ baseline（SPM 基线管理）/ stats（统计信息管理）/ full（全链路调优方案） |

## 输出示例

```
# OceanBase Oracle 租户执行计划调优方案

## 1. 环境概况
- 集群：obcluster_01
- 租户：ob_oracle_tenant（Oracle 模式）
- 计划缓存：512.60 MB / 1024.00 MB（使用率 50.1%）
- 计划缓存命中率：91.8%
- 计划数：2,345
- 淘汰次数：58
- Schema 数：3
- 评估时间：2026-08-20 14:00:00

## 2. 问题诊断

### 2.1 SQL_ID: A1B2C3D4E5F6G7H8
- SQL 文本：SELECT o.*, c.name FROM orders o JOIN customers c ON o.customer_id = c.id WHERE o.status = 'pending' AND o.create_time > SYSDATE - 365
- 执行次数：32,580
- 平均耗时：4.80s
- 计划缓存命中率：93%

### 2.2 执行计划分析
| 步骤 | 算子 | 对象名 | 行数估算 | 代价 | 问题 |
|------|------|--------|---------|------|------|
| 1 | TABLE SCAN | ORDERS | 3,200,000 | 62500 | 全表扫描，实际返回 520 行 |
| 2 | TABLE GET | CUSTOMERS | 1 | 2 | 正常 |
| 3 | NESTED-LOOP JOIN | | 520 | 63000 | 驱动表行数过大 |

### 2.3 关键发现
- ORDERS 表在 (STATUS, CREATE_TIME) 列上缺少复合索引，导致全表扫描
- 统计信息最后更新于 20 天前，ORDERS 表数据变化超过 35%
- 存在 2 个执行计划，当前使用计划（PLAN_HASH=123456）性能较差
- 分区表 P_ORDERS_2026 的统计信息未按分区粒度更新

## 3. 根因分析
- 问题类型：全表扫描 + 统计信息过时 + 分区统计缺失
- 根因：ORDERS 表缺乏 (STATUS, CREATE_TIME) 复合索引，优化器因统计信息过时且分区统计缺失，估算行数偏大，无法选择正确的执行计划

## 4. 调优方案

### 4.1 DBMS_STATS 统计信息刷新方案
| Schema | 表名 | 当前状态 | 建议操作 | 预期效果 |
|--------|------|---------|---------|---------|
| APP_USER | ORDERS | 20 天未更新 | DBMS_STATS.GATHER_TABLE_STATS(ownname=>'APP_USER', tabname=>'ORDERS', granularity=>'PARTITION') | 行数估算恢复准确 |
| APP_USER | ORDER_ITEMS | 10 天未更新 | DBMS_STATS.GATHER_TABLE_STATS(ownname=>'APP_USER', tabname=>'ORDER_ITEMS') | 行数估算恢复准确 |

### 4.2 SPM 基线管理方案
| SQL_ID | 当前计划 | 目标计划 | 操作 | 说明 |
|--------|---------|---------|------|------|
| A1B2C3D4E5F6G7H8 | 123456 | 789012 | LOAD_PLANS_FROM_CURSOR_CACHE | 固化 PLAN_HASH=789012 的优质计划 |

### 4.3 Outline 绑定方案（紧急修复）
| SQL_ID | Outline 名称 | 说明 |
|--------|-------------|------|
| A1B2C3D4E5F6G7H8 | outline_orders_pending | 临时绑定 INDEX(orders idx_orders_status_time) |

### 4.4 计划缓存优化方案
| 优化项 | 当前值 | 建议值 | 说明 |
|--------|--------|--------|------|
| plan_cache_percentage | 10 | 20 | 计划缓存使用率 50% 且有淘汰，建议增大 |

### 4.5 索引建议
| Schema | 表名 | 建议索引 | 索引类型 | 预期效果 |
|--------|------|---------|---------|---------|
| APP_USER | ORDERS | (STATUS, CREATE_TIME) | 复合索引（本地索引） | 消除全表扫描，预计耗时降至 0.08s 以内 |

## 5. Oracle 租户特有注意事项
| 项目 | 处理方式 | 说明 |
|------|---------|------|
| PL/SQL 对象 | 2 个 INVALID 对象需重新编译 | 包 PKG_ORDER_PROC 和函数 FN_CALC_TAX 状态异常 |
| 序列 | SEQ_ORDER_ID CACHE=20，建议调整为 1000 | 减少高并发下的序列 IO 争用 |
| DBLink | 远程表 CUSTOMERS_EXT 通过 DBLink 访问 | 执行计划在本地不可控，建议数据同步到本地 |
| 分区表 | ORDERS 表分区统计未按粒度收集 | 建议使用 GRANULARITY=>'PARTITION' 收集 |

## 6. 风险提示
- 创建本地索引期间可能短暂影响分区表 DML 性能，建议业务低峰期操作
- SPM 固化计划前需确认目标计划性能稳定
- DBMS_STATS 收集期间会占用一定系统资源，建议设置合理的 degree 参数
- PL/SQL 对象重新编译前需确认无依赖关系冲突

## 7. 执行计划对比
| 计划 | PLAN_HASH | 平均耗时 | 行数估算 | 代价 | 状态 |
|------|-----------|---------|---------|------|------|
| 当前计划 | 123456 | 4.80s | 3,200,000 | 63000 | 使用中（差） |
| 优质计划 | 789012 | 0.08s | 520 | 150 | 可用（优） |
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与方案设计。
- 不执行任何 DDL 变更（不创建/删除索引）、不修改 SQL 语句、不绑定执行计划（不执行 CREATE OUTLINE / ALTER BASELINE）、不刷新统计信息（不执行 DBMS_STATS.GATHER_*_STATS）、不调整系统参数（不执行 ALTER SYSTEM SET）、不清除计划缓存（不执行 ALTER SYSTEM FLUSH PLAN CACHE）。
- 全程可追溯、无高危。

## 功能限制
- 不执行 DDL 变更（不创建/删除索引）
- 不修改 SQL 语句
- 不绑定执行计划（不执行 CREATE OUTLINE / ALTER BASELINE 等）
- 不刷新统计信息（不执行 DBMS_STATS.GATHER_*_STATS）
- 不调整系统参数（不执行 ALTER SYSTEM SET）
- 不清除计划缓存（不执行 ALTER SYSTEM FLUSH PLAN CACHE）
- 不调用其它 Skill、不自动执行
- 仅适用于 OceanBase 4.x Oracle 租户，MySQL 租户请使用 `db-oceanbase-plan-tuning-mysql`

## 版本兼容性
- 目标端 OceanBase 4.x Oracle 模式
- 视图前缀：`SYS.GV$PLAN_CACHE_*` / `SYS.GV$OB_SQL_AUDIT` / `SYS.DBA_*`
- 统计信息视图：`SYS.DBA_TAB_STATISTICS` / `SYS.DBA_TAB_COL_STATISTICS` / `SYS.DBA_TAB_PARTITIONS`
- SPM 视图：`SYS.DBA_SQL_PLAN_BASELINES`
- Outline 视图：`SYS.DBA_OUTLINES`
- 使用 `ROWNUM` 进行结果集限制（Oracle 模式不支持 LIMIT）
- 时间函数使用 `SYSDATE` 替代 `NOW()`
- DBMS_STATS 统计信息收集为 Oracle 租户推荐方式

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x Oracle 租户，支持执行计划诊断、SPM 基线管理、DBMS_STATS 统计信息管理、计划缓存优化、Outline 绑定方案设计（含 Oracle 租户特有对象：PL/SQL/序列/DBLink/分区表）。