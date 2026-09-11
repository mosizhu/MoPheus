# prom-alert-handling-postgres

PostgreSQL 数据库 Prometheus 告警处理规则。定义 PG 数据库告警触发后的采集项、阈值判定、真实性校验方法与诊断要点，供告警调度智能体在降噪、真实性校验、诊断阶段引用。

---
name: prom-alert-handling-postgres
description: PostgreSQL 数据库 Prometheus 告警处理规则。定义 PG 数据库告警触发后的采集项、阈值判定、真实性校验方法与诊断要点，供告警调度智能体在降噪、真实性校验、诊断阶段引用。
---

# PostgreSQL 数据库告警处理规则

## 适用范围

本技能定义 PostgreSQL 数据库（category=database，component=postgres/pg/pgsql）的 Prometheus 告警处理规则。供告警调度智能体在**多层级降噪**、**告警真实性校验**、**诊断**阶段引用。

## 数据采集方式

PostgreSQL 通过 `swissql exec --profile-id <id> "<sql>"` 查询系统视图/统计视图。PG 连接 profile 通过 `swissql connections list --db-type postgres` 解析（按名称/标签匹配，如 role=primary、env=production）。常用视图：`pg_stat_activity`、`pg_stat_database`、`pg_stat_replication`、`pg_locks`、`pg_stat_statements`、`pg_database`、`pg_tablespace`。

> 注意：KingbaseES（人大金仓）等 PG 兼容数据库也注册为 `db_type=postgres`，采集 SQL 基本兼容，诊断时需注意厂商差异。

## 规则结构说明（可拓展）

每条规则遵循统一 schema，便于新增告警类型：

```
alertname: 告警名称
采集项:    用于校验/诊断的 SQL 或指标
阈值判定:  判定为真实告警的量化条件
校验方法:  真实性校验的具体动作
诊断要点:  根因分析关注点
风险等级:  L1只读 / L2安全修复 / L3高危
```

## 告警规则表

### 1. PGInstanceDown（实例不可达）
- 采集项: `SELECT pg_is_in_recovery();` / `SELECT version();`；连接测试
- 阈值判定: 实例连接失败或不可达持续 ≥ 2 分钟
- 校验方法: 重试连接；`swissql connections test <profile-id>`；检查 PG 进程与主机/网络
- 诊断要点: 区分实例宕机 vs 网络分区 vs 连接数耗尽；检查 postgres 服务进程与日志
- 风险等级: L1（诊断）/ L3（若需重启实例）

### 2. PGConnectionHigh（连接数过高）
- 采集项: `SELECT count(*) FROM pg_stat_activity;` 对比 `SHOW max_connections;`
- 阈值判定: 当前连接数 ≥ max_connections 的 85%
- 校验方法: 二次查询确认；按 state/datname/usename 分组统计连接
- 诊断要点: 定位连接来源（应用/连接池/工具）；检查是否存在连接泄漏；评估是否需要扩容或调大 max_connections
- 风险等级: L1

### 3. PGSlowQuery（慢查询）
- 采集项: `SELECT * FROM pg_stat_statements ORDER BY mean_exec_time DESC LIMIT 20;`（需启用 pg_stat_statements 扩展）
- 阈值判定: 存在单条耗时超过阈值（如 5s）的 SQL，或慢查询数量持续上升
- 校验方法: 查询执行计划（EXPLAIN）；确认是否持续出现；对比历史基线
- 诊断要点: 定位慢 SQL；分析执行计划（全表扫描/缺索引/统计信息过期）；评估优化方案
- 风险等级: L1

### 4. PGLockWait（锁等待）
- 采集项: `SELECT * FROM pg_locks WHERE NOT granted;` / 结合 `pg_stat_activity` 查阻塞链
- 阈值判定: 存在锁等待会话持续超过阈值（如 30s）
- 校验方法: 查询锁等待链；确认阻塞源事务（`pg_blocking_pids()`）
- 诊断要点: 定位阻塞事务与等待会话；分析长事务未提交原因；评估是否需终止阻塞会话（L2，需二次确认）
- 风险等级: L1（诊断）/ L2（终止会话，需确认）

### 5. PGDiskUsageHigh（磁盘/表空间使用率高）
- 采集项: `SELECT pg_database_size(datname) FROM pg_database;` / `SELECT * FROM pg_tablespace;`；结合主机 `df -h`
- 阈值判定: 数据库/表空间占用磁盘使用率 ≥ 85%
- 低风险判定: 使用率 < 50%（远低于真实风险阈值 85%）时判定为待观察/低风险，不视为真实风险
- 校验方法: 二次查询确认；检查各库/表增长趋势；`df -h` 确认主机磁盘
- 诊断要点: 定位增长最快的库/表；评估清理（VACUUM/归档）或扩容方案
- 风险等级: L1

### 6. PGBufferHitLow（缓存命中率低）
- 采集项: `SELECT blks_hit, blks_read, blks_hit::float/(blks_hit+blks_read) AS hit_ratio FROM pg_stat_database WHERE datname=current_database();`
- 阈值判定: 缓存命中率 < 95%
- 校验方法: 二次采样确认；对比历史基线
- 诊断要点: 分析 shared_buffers 配置；评估是否需要调整内存参数
- 风险等级: L1

### 7. PGSessionHigh（会话数异常）
- 采集项: `SELECT state, count(*) FROM pg_stat_activity GROUP BY state;`
- 阈值判定: 活跃会话数异常升高（如 idle in transaction 大量堆积）
- 校验方法: 按 state/datname/usename 分组确认
- 诊断要点: 定位异常会话来源；区分正常业务高峰 vs 异常（如事务未提交导致 idle in transaction 堆积）
- 风险等级: L1

### 8. PGReplicationLag（主备复制延迟）
- 采集项: `SELECT * FROM pg_stat_replication;`（主库）；备库 `SELECT now() - pg_last_xact_replay_timestamp() AS lag;`
- 阈值判定: 主备同步延迟超过阈值（如 30s）
- 校验方法: 二次查询确认；检查 WAL 发送/接收状态
- 诊断要点: 分析延迟原因（网络/备库负载/磁盘）；评估 RPO 风险
- 风险等级: L1

### 9. PGXIDWraparound（事务 ID 回卷风险）
- 采集项: `SELECT datname, age(datfrozenxid) FROM pg_database ORDER BY age(datfrozenxid) DESC;`
- 阈值判定: `age(datfrozenxid)` 接近 2^31（约 21 亿）的阈值（如 ≥ 15 亿）
- 校验方法: 二次查询确认；检查 autovacuum 是否正常执行
- 诊断要点: 定位未及时 VACUUM 的库；检查 autovacuum 配置与运行状态；评估是否需要手动 VACUUM FREEZE（L2，需确认）
- 风险等级: L1（诊断）/ L2（手动 VACUUM，需确认）

### 10. PGDeadlock（死锁）
- 采集项: `SELECT datname, deadlocks FROM pg_stat_database;` 对比增量
- 阈值判定: deadlocks 计数在短时间内明显增加
- 校验方法: 二次采样确认；检查 PG 日志中的死锁详情
- 诊断要点: 定位死锁涉及的 SQL 与事务；分析锁顺序；评估应用层优化
- 风险等级: L1

### 11. PGErrorLog（错误日志告警）
- 采集项: 查询 PG 错误日志（log_destination=stderr/csvlog 时读取日志文件）
- 阈值判定: 日志出现 ERROR/FATAL/严重错误
- 校验方法: 读取日志上下文确认
- 诊断要点: 定位错误类型（连接失败/权限/磁盘满/复制中断）；评估影响范围
- 风险等级: L1

## 差异化适配要点

- **PG 统计视图体系**：PG 使用 `pg_stat_*` / `pg_locks` / `pg_stat_statements` 等视图，与 DM/OB 不同，需用 PG 专用视图
- **连接解析**：通过 `swissql connections list --db-type postgres` 按名称/标签（env/role）解析 PG 连接，可能多个实例需逐个校验；KingbaseES 等兼容库也在此类型下
- **主备架构**：PG 主备通过流复制（streaming replication），复制延迟告警需区分主库 `pg_stat_replication` 与备库 `pg_last_xact_replay_timestamp()`
- **事务回卷**：PG 特有的事务 ID 回卷（XID wraparound）风险，需关注 `age(datfrozenxid)` 与 autovacuum 状态
- **只读优先**：诊断一律只读；终止会话、手动 VACUUM 等变更操作需二次确认并标注风险等级

## 可拓展说明

新增 PG 告警类型时，按上述 schema 追加规则即可。新增其他数据库类型时，参照本技能与 `prom-alert-handling-dm` / `prom-alert-handling-ob` 创建对应处理技能，并在告警调度智能体中注册 category/component → 处理技能的映射。