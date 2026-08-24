# OceanBase Oracle 租户实时指标监控 说明文档

## 能力简介
本技能为只读实时指标采集技能，基于 `SYS.GV$OB_*` / `SYS.DBA_OB_*` 系列系统视图，对 OceanBase Oracle 租户进行 12 项实时性能指标采集（QPS、TPS、SQL RT、活跃会话、CPU/内存/磁盘使用率、IOPS、Plan Cache 命中率、连接使用率、MemStore 使用率、RPC 流量），通过两次快照差值计算速率类指标，对照基线表分级评估（ok/warning/critical），输出结构化实时监控报告。仅适用于 Oracle 租户模式。

## 适用场景
- 实时性能监控与资源使用率检查
- 压测期间性能指标实时观测
- 异常排查时的实时指标快照采集
- 资源使用率趋势分析

## 触发话术
- "查看 OceanBase Oracle 租户当前的实时性能指标"
- "采集一下 OceanBase Oracle 租户的 QPS、TPS 和 SQL 响应时间"
- "监控 OceanBase Oracle 租户的 CPU、内存和磁盘使用情况"
- "帮我看一下 OceanBase Oracle 租户的 IOPS 和 Plan Cache 命中率"
- "OceanBase Oracle 租户实时指标快照"
- "压测期间实时监控一下 OceanBase Oracle 租户的性能指标"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | OceanBase 实例地址（host:port） |
| tenant_name | string | 否 | | 指定租户名（不填则监控所有 Oracle 租户） |
| snapshot_interval | number | 否 | 5 | 快照间隔秒数（用于计算 QPS/TPS/IOPS 等速率指标） |
| metric_type | string | 否 | | 指标类型：qps/tps/rt/session/resource/cache/iops（可选，为空则全量采集） |

## 输出示例

```
# OceanBase Oracle 租户实时指标报告
> 实例: 10.0.0.1:2881 | 时间: 2026-08-19 15:00:00
> 租户范围: 所有 Oracle 租户
> 快照间隔: 5s
> 概览: 共检查 12 项 | 严重 0 项 | 警告 1 项 | 正常 11 项

## 速率类指标（5s 间隔差值）

| 租户 | QPS | TPS | 读 IOPS | 写 IOPS | RPC In/s | RPC Out/s |
|------|-----|-----|---------|---------|----------|-----------|
| oracle_tenant_01 | 1234 | 56 | 200 | 150 | 5000 | 4800 |

## 节点资源概览

| 节点 IP | Zone | CPU 分配率 | 内存分配率 | 磁盘使用率 | 状态 |
|---------|------|-----------|-----------|-----------|------|
| 10.0.0.1 | zone1 | 45% | 60% | 35% | ACTIVE |
| 10.0.0.2 | zone2 | 50% | 62% | 38% | ACTIVE |
| 10.0.0.3 | zone3 | 48% | 58% | 32% | ACTIVE |

## 各租户实时指标详情

### 租户: oracle_tenant_01
| 指标 | 当前值 | 状态 | 基线 |
|------|--------|------|------|
| QPS | 1234 | ok | 正常波动 ±20% |
| TPS | 56 | ok | 正常波动 ±20% |
| SQL 平均 RT | 5.2ms | ok | 警告>10ms 严重>100ms |
| 慢 SQL 占比 | 0.3% | ok | 警告>1% 严重>5% |
| 活跃会话数 | 23 | ok | 警告>50 严重>100 |
| 连接使用率 | 45% | ok | 警告>70% 严重>85% |
| MemStore 使用率 | 72% | warning | 警告>70% 严重>85% |
| Plan Cache 命中率 | 95.2% | ok | 警告<90% 严重<70% |
| 读 IOPS | 200 | ok | 正常波动 ±50% |
| 写 IOPS | 150 | ok | 正常波动 ±50% |

## 建议
- warning: oracle_tenant_01 的 MemStore 使用率 72% 已超过警告阈值 70%，建议关注转储频率，必要时触发手动转储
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
- 仅适用于 Oracle 租户模式，MySQL 租户请使用 `db-oceanbase-monitor-realtime-mysql`

## 版本兼容性
- 支持 OceanBase 4.x Oracle 租户模式
- 视图前缀：`SYS.GV$OB_*` / `SYS.DBA_OB_*`
- 使用 `SYSDATE - INTERVAL 'N' MINUTE` / `(date1 - date2) * 24 * 3600` 计算时间范围
- `GV$OB_SYSSTAT` 中 `STAT_NAME` 用于匹配累积统计指标
- 3.x 版本视图名称有差异，不在本技能支持范围内

## 版本记录
- v1.0.0（2026-08-19）：初始版本，基于 OceanBase 4.x Oracle 租户的系统视图进行 12 项实时指标采集与监控报告输出。