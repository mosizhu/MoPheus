# OceanBase Oracle 租户异常检测 说明文档

## 能力简介
本技能为只读异常检测技能，基于 `SYS.GV$OB_*` / `SYS.DBA_OB_*` 系列系统视图，对 OceanBase Oracle 租户进行 10 维度 24 项异常检测（会话异常、SQL 性能异常、资源异常、锁异常、连接异常、MemStore 异常、等待事件异常、事务异常、节点异常、副本异常），对照基线表分级评估（ok/warning/critical），输出结构化异常检测报告。仅适用于 Oracle 租户模式。

## 适用场景
- 周期性异常检测与健康度评估
- 突发性能问题快速定位异常维度
- 容量预警与资源瓶颈检测
- 异常根因分析辅助（提供异常维度线索）

## 触发话术
- "检测 OceanBase Oracle 租户的异常情况"
- "帮我排查 OceanBase Oracle 租户有没有异常"
- "OceanBase Oracle 租户异常检测"
- "检查一下 OceanBase Oracle 租户的会话、SQL 性能和资源有没有异常"
- "OceanBase Oracle 租户健康度异常检测"
- "扫描 OceanBase Oracle 租户的锁等待、长事务和慢查询异常"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | OceanBase 实例地址（host:port） |
| tenant_name | string | 否 | | 指定租户名（不填则检测所有 Oracle 租户） |
| lookback_minutes | number | 否 | 30 | 回溯时间窗口（分钟，用于检测近期异常） |
| anomaly_type | string | 否 | | 异常类型：session/sql/resource/lock/connection/memstore/waitevent/transaction/node/replica（可选，为空则全量检测） |

## 输出示例

```
# OceanBase Oracle 租户异常检测报告
> 实例: 10.0.0.1:2881 | 时间: 2026-08-19 15:00:00
> 租户范围: 所有 Oracle 租户
> 回溯窗口: 30 分钟
> 概览: 共检测 10 维度 24 项 | 严重 2 项 | 警告 3 项 | 正常 19 项

## 异常总览

| 异常维度 | 租户 | 检测项 | 当前值 | 严重程度 | 阈值 |
|---------|------|--------|--------|---------|------|
| SQL 性能 | oracle_01 | 慢查询数(30min) | 60 | critical | 严重>50 |
| 连接异常 | oracle_01 | 连接使用率 | 88% | critical | 严重>85% |
| 会话异常 | oracle_01 | 活跃会话数 | 75 | warning | 警告>50 |
| MemStore | oracle_02 | MemStore 使用率 | 78% | warning | 警告>70% |
| 资源异常 | 10.0.0.2 | 内存使用率 | 82% | warning | 警告>70% |

## 各维度异常详情

### 1. 会话异常
| 租户 | 活跃会话 | 阻塞会话 | 最长运行(s) | 状态 |
|------|---------|---------|------------|------|
| oracle_01 | 75 | 2 | 180 | warning |
| oracle_02 | 23 | 0 | 15 | ok |

### 3. 资源异常
| 节点 IP | Zone | CPU 使用率 | 内存使用率 | 磁盘使用率 | 状态 |
|---------|------|-----------|-----------|-----------|------|
| 10.0.0.1 | zone1 | 65% | 60% | 45% | ok |
| 10.0.0.2 | zone2 | 55% | 82% | 50% | warning |
| 10.0.0.3 | zone3 | 48% | 58% | 32% | ok |

### 7. 等待事件异常
| 租户 | TOP 等待事件 | 等待次数 | 总耗时(ms) | 平均耗时(ms) |
|------|------------|---------|-----------|------------|
| oracle_01 | db file sequential read | 5000 | 2500 | 0.5 |
| oracle_01 | log file sync | 2000 | 800 | 0.4 |

## 建议
- critical: oracle_01 慢查询数(30min) 60 超过严重阈值 50，建议立即查看 TOP 慢 SQL 详情并分析执行计划
- critical: oracle_01 连接使用率 88% 超过严重阈值 85%，存在连接池耗尽风险，建议扩容或限制连接数
- warning: oracle_01 活跃会话数 75 超过警告阈值 50，建议关注会话堆积趋势
- warning: oracle_02 MemStore 使用率 78% 超过警告阈值 70%，建议关注转储频率
- warning: 10.0.0.2 内存使用率 82% 超过警告阈值 70%，建议评估是否需要扩容
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与报告。
- 不执行任何 DDL/DML、不调整系统参数、不终止会话，全程可追溯、无高危。

## 功能限制
- 不执行任何写操作（INSERT/UPDATE/DELETE/DDL）
- 不修改配置参数（不执行 `ALTER SYSTEM SET`）
- 不执行自动修复脚本
- 不终止会话（不执行 `ALTER SYSTEM KILL SESSION`）
- 不调用其它 Skill、不自动修复
- 仅适用于 Oracle 租户模式，MySQL 租户请使用 `db-oceanbase-monitor-anomaly-mysql`

## 版本兼容性
- 支持 OceanBase 4.x Oracle 租户模式
- 视图前缀：`SYS.GV$OB_*` / `SYS.DBA_OB_*`
- 使用 `SYSDATE - INTERVAL 'N' MINUTE` / `(date1 - date2) * 24 * 3600` 计算时间范围
- 3.x 版本视图名称有差异，不在本技能支持范围内

## 版本记录
- v1.0.0（2026-08-19）：初始版本，基于 OceanBase 4.x Oracle 租户的系统视图进行 10 维度 24 项异常检测与报告输出。