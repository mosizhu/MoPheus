# OceanBase Oracle 租户 AWR 报告分析 说明文档

## 能力简介
本技能为只读诊断技能，基于 `SYS.GV$OB_AWR_*` 系列 AWR 快照视图，对数据库负载进行多维度分析（DB Time / CPU / IO / 等待事件 / SQL 负载画像 / 缓存命中率），并产出性能瓶颈定位与优化建议（不执行任何变更）。仅适用于 Oracle 租户模式。

## 适用场景
- AWR 报告生成与解读
- 数据库负载分析（DB Time 变化趋势、资源消耗画像）
- 性能瓶颈定位（CPU 瓶颈 / IO 瓶颈 / 等待事件瓶颈 / 内存瓶颈）
- SQL 负载画像（高耗时 SQL、高执行频次 SQL、高逻辑读 SQL）
- 等待事件排查（锁等待、IO 等待、网络等待、RPC 等待）
- IO 与内存瓶颈诊断（IOPS、Buffer Pool 命中率、Plan Cache 命中率）
- 数据库健康度巡检（基于 AWR 快照区间）

## 触发话术
- "帮我生成 OceanBase Oracle 租户的 AWR 报告分析"
- "分析一下 OceanBase Oracle 租户最近一段时间的数据库负载"
- "看看 OceanBase Oracle 租户的 TOP 10 慢 SQL"
- "OceanBase Oracle 租户等待事件分析，看看瓶颈在哪里"
- "检查 OceanBase Oracle 租户的 Buffer Pool 命中率和 Plan Cache 命中率"
- "OceanBase Oracle AWR 负载诊断"
- "帮我看看 OceanBase Oracle 租户数据库 IO 有没有瓶颈"
- "OceanBase Oracle AWR 报告解读"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | OceanBase 实例地址（host:port） |
| snap_id_start | integer | 否 | 0 | AWR 起始快照 ID（不填则自动取最近两个快照） |
| snap_id_end | integer | 否 | 0 | AWR 结束快照 ID（不填则自动取最近快照） |
| top_n | integer | 否 | 10 | TOP N SQL 数量 |

## 输出示例

```
=== OceanBase Oracle 租户 AWR 负载分析报告 ===
分析区间: SNAP_ID 1001 → 1002
时间范围: 2026-08-18 14:00:00 → 2026-08-18 15:00:00（60 分钟）

--- 负载总览 ---
Elapsed Time:        3600.00 sec
DB Time:             450.00 sec
DB Time per Second:   0.13（正常）
CPU Time:            320.00 sec（71.1%）
IO Wait:              80.00 sec（17.8%）
Concurrency Wait:     30.00 sec（6.7%）
Other Wait:           20.00 sec（4.4%）

--- 关键指标 ---
Logical Reads/sec:    12,500.00
Physical Reads/sec:      85.00
Redo Size/sec:           2.30 MB
User Calls/sec:         350.00
Executions/sec:         280.00
Commits/sec:             45.00
Hard Parse Ratio:         5.20%（正常）
Buffer Pool Hit Ratio:   99.32%（正常）
Plan Cache Hit Ratio:    92.50%（正常）

--- TOP 5 SQL（按 Elapsed Time） ---
1. SQL_ID: A1B2C3D4E5F6G7H8
   SQL 预览: SELECT o.*, c.name FROM orders o JOIN customers c ON o.cust_id = c.id WHERE o.status = 'pending'
   执行次数: 8,500  总耗时: 125.30s  平均耗时: 14.74ms
   CPU: 98.20s | IO Wait: 18.50s | App Wait: 5.10s
   平均 Buffer Gets: 12,500  平均 Disk Reads: 85

2. SQL_ID: B2C3D4E5F6G7H8I9
   ...

--- Top Wait Events ---
1. db file sequential read  | User I/O    | 45.20s (56.5%)
2. log file sync            | Commit      | 18.30s (22.9%)
3. buffer busy waits        | Concurrency |  8.50s (10.6%)
4. SQL*Net message from client | Network  |  5.20s (6.5%)
5. latch: cache buffers chains | Concurrency | 2.80s (3.5%)

--- 综合诊断结论 ---
1. 负载正常：DB Time per Second = 0.13，系统整体负载较低
2. Buffer Pool 命中率 99.32%，物理读压力小
3. 等待事件以单块读（db file sequential read）为主，建议检查索引使用情况
4. SQL_ID A1B2C3D4E5F6G7H8 消耗了 27.8% 的 DB Time，建议优先优化
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与参考。
- 不执行任何 DDL/DML、不调整系统参数、不终止会话，全程可追溯、无高危。

## 功能限制
- 不创建 AWR 快照（DBMS_WORKLOAD_REPOSITORY.CREATE_SNAPSHOT）
- 不删除 AWR 快照（DBMS_WORKLOAD_REPOSITORY.DROP_SNAPSHOT_RANGE）
- 不修改 AWR 保留策略（DBMS_WORKLOAD_REPOSITORY.MODIFY_SNAPSHOT_SETTINGS）
- 不调整系统参数（ALTER SYSTEM SET）
- 不调整内存配置
- 不终止会话（ALTER SYSTEM KILL SESSION）
- 不调用其它 Skill、不自动修复
- 仅适用于 Oracle 租户模式，MySQL 租户请使用 `db-oceanbase-diagnose-awr-mysql`

## 版本兼容性
- 支持 OceanBase 4.x Oracle 租户模式
- 视图前缀：`SYS.GV$OB_AWR_*`
- 使用 `ROWNUM` 限制分页，`SYSDATE - N/1440` 计算时间范围
- 3.x 版本 AWR 视图名称有差异，不在本技能支持范围内

## 版本记录
- v1.0.0（2026-08-18）：初始版本，基于 OceanBase 4.x Oracle 租户的 GV$OB_AWR_* 系列视图进行 AWR 报告分析与性能诊断。