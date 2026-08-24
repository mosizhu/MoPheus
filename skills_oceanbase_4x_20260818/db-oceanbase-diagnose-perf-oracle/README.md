# OceanBase Oracle 租户综合性能诊断 说明文档

## 能力简介
本技能为只读综合诊断技能，覆盖实例概览、SQL 负载、锁与等待、内存缓存、IO 磁盘、配置参数六大维度，一次性产出数据库性能健康度报告（不执行任何变更）。仅适用于 Oracle 租户模式。

## 适用场景
- 数据库综合性能健康度巡检
- 多维度性能瓶颈定位（CPU / IO / 内存 / 锁 / 网络）
- 容量评估基线采集（会话数、连接数、IOPS、吞吐量）
- 异常排查初筛（通过多维度交叉分析快速定位异常方向）
- 上线前性能基线检查
- 日常运维巡检报告生成

## 触发话术
- "帮我做一次 OceanBase Oracle 租户的综合性能诊断"
- "OceanBase Oracle 租户性能巡检"
- "全面诊断一下 OceanBase Oracle 租户的性能状况"
- "OceanBase Oracle 租户健康度检查"
- "帮我看看 OceanBase Oracle 租户的整体性能瓶颈在哪里"
- "OceanBase Oracle 综合性能诊断报告"
- "检查 OceanBase Oracle 租户的会话、SQL、锁、内存、IO 情况"
- "OceanBase Oracle 租户上线前性能基线检查"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | OceanBase 实例地址（host:port） |
| top_n | integer | 否 | 10 | TOP N SQL 数量 |
| time_range_minutes | integer | 否 | 60 | SQL 审计分析时间范围（分钟） |
| diagnose_scope | string | 否 | full | 诊断范围：full（全维度）/ sql（仅 SQL 负载）/ lock（仅锁与等待）/ memory（仅内存与缓存）/ io（仅 IO 与磁盘）/ overview（仅概览与配置） |

## 输出示例

```
=== OceanBase Oracle 租户综合性能诊断报告 ===
诊断时间: 2026-08-18 15:30:00
分析范围: 最近 60 分钟

--- 实例概览 ---
版本: 4.2.0.0 | 运行时长: 35 天 | 节点数: 3
租户规格: 8 CPU / 32 GB 内存

--- 健康度评分 ---
[✓] 会话与连接: 正常 (活跃 12, 空闲 45, 长事务 0)
[!] SQL 负载:   需关注 (平均耗时 0.85s, 全表扫描 8 条)
[✓] 锁与等待:   正常 (锁等待 0, 死锁 0)
[✓] 内存与缓存: 正常 (MemStore 45%, Plan Cache 命中 93%)
[✓] IO 与磁盘:  正常 (数据盘 52%, IO 等待 3.2ms)
[✓] 配置参数:   正常

--- 会话与连接 ---
总连接数: 57 | 活跃: 12 | 空闲: 45
长事务: 0 个

--- TOP 5 SQL（按总耗时） ---
1. SQL_ID: A1B2C3D4E5F6G7H8
   SQL 预览: SELECT o.*, c.name FROM orders o JOIN customers c ON ...
   执行次数: 3,200  平均耗时: 850ms  最大耗时: 3.2s
   耗时分解: 执行 720ms(85%) | 排队 80ms(9%) | 计划 30ms(4%) | 解码 20ms(2%)
   计划缓存命中率: 95%

2. SQL_ID: B2C3D4E5F6G7H8I9
   ...

--- 锁与等待 ---
当前锁等待: 0 个会话
近 60 分钟死锁: 0 次
Top Wait Events:
  1. db file sequential read (User I/O) - 45.2s (56.5%)
  2. log file sync (Commit) - 18.3s (22.9%)

--- 内存与缓存 ---
MemStore 使用率: 45.2% (14.4 GB / 32 GB)
Plan Cache 命中率: 93.5%
KVCache 命中率: 99.2%

--- IO 与磁盘 ---
数据盘使用率: 52.3% (156.9 GB / 300 GB)
IO 读延迟: 3.2ms | IO 写延迟: 1.8ms

--- 综合诊断结论 ---
1. 整体健康度良好，无严重异常
2. SQL 负载需关注：平均耗时 0.85s，有 8 条全表扫描 SQL
3. 建议优先优化全表扫描 SQL，为高频查询创建复合索引
4. MemStore 使用率 45%，处于正常范围
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与参考。
- 不执行任何 DDL/DML、不调整系统参数、不终止会话，全程可追溯、无高危。

## 功能限制
- 不创建索引（CREATE INDEX）
- 不修改 SQL 语句
- 不刷新统计信息（DBMS_STATS）
- 不调整系统参数（ALTER SYSTEM SET）
- 不清除缓存（ALTER SYSTEM FLUSH PLAN CACHE / MEMSTORE）
- 不终止会话（ALTER SYSTEM KILL SESSION）
- 不调用其它 Skill、不自动修复
- 仅适用于 Oracle 租户模式，MySQL 租户请使用 `db-oceanbase-diagnose-perf-mysql`

## 诊断维度说明

| 维度 | 检查内容 | 关键指标 |
|------|---------|---------|
| 实例概览 | 版本、运行时长、资源规格、关键参数 | 版本号、uptime、CPU/内存规格 |
| 会话与连接 | 活跃会话分布、连接数使用率、长事务 | 活跃连接数、长事务数量 |
| SQL 负载 | TOP N 慢查询、执行计划、耗时分解、全表扫描 | 平均耗时、全表扫描 SQL 数、计划缓存命中率 |
| 锁与等待 | 锁等待链、等待事件分布、死锁历史 | 锁等待会话数、等待时长、死锁频率 |
| 内存与缓存 | MemStore、Plan Cache、KVCache | 使用率、命中率 |
| IO 与磁盘 | IOPS、吞吐量、磁盘使用率 | IO 延迟、磁盘使用率 |
| 配置参数 | 内存、并发、缓存、IO 关键参数合理性 | 参数值合理性检查 |

## 版本兼容性
- 支持 OceanBase 4.x Oracle 租户模式
- 视图前缀：`SYS.GV$OB_*`
- 使用 `ROWNUM` 限制分页，`SYSDATE - N/1440` 计算时间范围
- `SUBSTR` 截取字符串，`TO_NUMBER` 类型转换
- 3.x 版本部分视图名称有差异，不在本技能支持范围内

## 版本记录
- v1.0.0（2026-08-18）：初始版本，基于 OceanBase 4.x Oracle 租户的 GV$OB_* 系列视图进行综合性能诊断。