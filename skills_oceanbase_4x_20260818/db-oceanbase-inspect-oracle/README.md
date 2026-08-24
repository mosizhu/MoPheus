# OceanBase Oracle 租户巡检 说明文档

## 能力简介
本技能为只读巡检技能，基于 `SYS.GV$OB_*` / `SYS.DBA_OB_*` 系列系统视图，对 OceanBase Oracle 租户进行 12 维度健康巡检（集群节点、租户资源、连接、副本、合并、备份、慢查询、锁等待、长事务、MemStore、Plan Cache、无主键表），对照统一阈值表分级评估（ok/warning/critical），输出结构化巡检报告。仅适用于 Oracle 租户模式。

## 适用场景
- 实例健康巡检与交付前检查
- 周期性健康评估与异常项快速定位
- 巡检报告自动生成（Markdown/HTML）
- 集群资源使用趋势分析

## 触发话术
- "对 OceanBase Oracle 租户做一次巡检"
- "生成一份 OceanBase Oracle 租户健康检查报告"
- "巡检一下 OceanBase Oracle 租户的连接数、MemStore 和备份状态"
- "检查 OceanBase Oracle 租户的副本状态和合并情况"
- "OceanBase Oracle 租户巡检报告"
- "帮我看看 OceanBase Oracle 租户有没有异常的慢查询和锁等待"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | OceanBase 实例地址（host:port） |
| tenant_name | string | 否 | | 指定租户名（不填则巡检所有 Oracle 租户） |
| report_format | string | 否 | markdown | 报告格式：markdown/html（可选） |

## 输出示例

```
# OceanBase Oracle 租户巡检报告
> 实例: 10.0.0.1:2881 | 时间: 2026-08-18 15:00:00
> 租户范围: 所有 Oracle 租户
> 概览: 共检查 12 项 | 严重 0 项 | 警告 2 项 | 正常 10 项

## 集群节点状态
| 节点 IP | Zone | 状态 | 版本 | 启动时间 |
|---------|------|------|------|---------|
| 10.0.0.1 | zone1 | ACTIVE | 4.2.0.0 | 2026-08-01 08:00:00 |
| 10.0.0.2 | zone2 | ACTIVE | 4.2.0.0 | 2026-08-01 08:05:00 |
| 10.0.0.3 | zone3 | ACTIVE | 4.2.0.0 | 2026-08-01 08:10:00 |

## 各租户巡检详情

### 租户: oracle_tenant_01
| 检查项 | 当前值 | 状态 | 阈值 |
|--------|--------|------|------|
| 连接使用率 | 45% | ok | 警告>70% 严重>85% |
| 活跃会话数 | 12 | ok | 警告>50 严重>100 |
| 副本状态异常 | 0 | ok | 警告>0 严重>5 |
| 合并耗时 | 120s | ok | 警告>300s 严重>900s |
| 最近备份 | 6h 前 | ok | 警告>24h 严重>72h |
| 慢查询数(1h) | 3 | ok | 警告>10 严重>50 |
| 锁等待数 | 0 | ok | 警告>0 严重>5 |
| 长事务数 | 1 | warning | 警告>0 严重>3 |
| MemStore 使用率 | 65% | ok | 警告>70% 严重>85% |
| Plan Cache 命中率 | 95.2% | ok | 警告<90% 严重<70% |
| 无主键表数 | 0 | ok | 警告>0 严重>5 |

## 建议
- warning: 长事务数 1，存在超过 60s 的活跃事务，建议关注事务执行效率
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
- 仅适用于 Oracle 租户模式，MySQL 租户请使用 `db-oceanbase-inspect-mysql`

## 版本兼容性
- 支持 OceanBase 4.x Oracle 租户模式
- 视图前缀：`SYS.GV$OB_*` / `SYS.DBA_OB_*`
- 使用 `ROWNUM` 限制分页，`SYSDATE - N` / `(date1 - date2) * 24 * 3600` 计算时间范围
- 3.x 版本视图名称有差异，不在本技能支持范围内

## 版本记录
- v1.0.0（2026-08-18）：初始版本，基于 OceanBase 4.x Oracle 租户的系统视图进行 12 维度健康巡检与报告输出。