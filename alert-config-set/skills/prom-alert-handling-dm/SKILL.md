# prom-alert-handling-dm

DM（达梦）数据库 Prometheus 告警处理规则。定义达梦数据库告警触发后的采集项、阈值判定、真实性校验方法与诊断要点，供告警调度智能体在降噪、真实性校验、诊断阶段引用。

---
name: prom-alert-handling-dm
description: DM（达梦）数据库 Prometheus 告警处理规则。定义达梦数据库告警触发后的采集项、阈值判定、真实性校验方法与诊断要点，供告警调度智能体在降噪、真实性校验、诊断阶段引用。
---

# DM（达梦）数据库告警处理规则

## 适用范围

本技能定义 DM（达梦）数据库（category=database，component=dm）的 Prometheus 告警处理规则。供告警调度智能体在**多层级降噪**、**告警真实性校验**、**诊断**阶段引用。

## 数据采集方式

达梦数据库通过 `swissql exec --profile-id <id> "<sql>"` 查询系统视图。达梦连接 profile 通过 `swissql connections list --db-type dm` 解析（按名称/标签匹配）。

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

## 校验原则（防上下文污染）

真实性校验**只基于当前实时采集数据**（swissql 当前值 + Prometheus 当前值）判定，**禁止引用历史工单/历史扩容记录/历史事件来否定当前告警**。历史工单仅可作背景参考，不得作为"误报"的判定依据；判定必须基于当前指标是否超阈值。若 swissql 与 Prometheus 数据不一致，以实际数据库当前值为准，并标注数据源差异。每个告警独立判断，不受之前告警影响。

## 告警规则表

### 1. DMInstanceDown（实例不可达）
- 采集项: `SELECT STATUS$, MODE$ FROM V$INSTANCE;`；连接测试
- 阈值判定: 实例状态非 OPEN 或连接失败持续 ≥ 2 分钟
- 校验方法: 重试连接；`swissql connections test <profile-id>`；检查主机/网络
- 诊断要点: 区分实例宕机 vs 网络分区 vs 连接数耗尽；检查 DM 服务进程与日志
- 风险等级: L1（诊断）/ L3（若需重启实例）

### 2. DMConnectionHigh（连接数过高）
- 采集项: `SELECT COUNT(*) FROM V$SESSIONS;` 对比 `V$DM_INI` 中 MAX_SESSIONS
- 阈值判定: 当前会话数 ≥ MAX_SESSIONS 的 85%
- 校验方法: 二次查询确认；按用户/状态分组统计会话
- 诊断要点: 定位连接来源（应用/工具）；检查是否存在连接泄漏；评估是否需要扩容
- 风险等级: L1

### 3. DMSlowQuery（慢查询）
- 采集项: `SELECT * FROM V$SQLSTAT ORDER BY ELAPSED_TIME DESC;`（参考 db-dm-top-sql / db-dm-slow-query-find 技能）
- 阈值判定: 存在单条耗时超过阈值（如 5s）的 SQL
- 校验方法: 查询执行计划；确认是否持续出现
- 诊断要点: 定位慢 SQL；分析执行计划（全表扫描/缺索引）；评估优化方案
- 风险等级: L1

### 4. DMLockWait（锁等待）
- 采集项: `SELECT * FROM V$LOCK;` / `V$LOCK_WAIT;`（参考 db-dm-session-kill 技能）
- 阈值判定: 存在锁等待会话持续超过阈值
- 校验方法: 查询锁等待链；确认阻塞源会话
- 诊断要点: 定位阻塞会话与等待会话；分析事务未提交原因；评估是否需终止阻塞会话（L2，需二次确认）
- 风险等级: L1（诊断）/ L2（终止会话，需确认）

### 5. DMDiskUsageHigh（表空间/磁盘使用率高）
- 采集项: `SELECT * FROM V$DATAFILE;` / `SELECT * FROM DBA_DATA_FILES;`
- 阈值判定: 表空间使用率 ≥ 85%
- 低风险判定: 表空间使用率 < 50%（远低于真实风险阈值 85%）时判定为待观察/低风险，不视为真实风险；建议将演示/测试环境的告警触发阈值从 20% 提升至 50%，降低高频噪音
- 校验方法: 二次查询确认；检查各表空间增长趋势
- 诊断要点: 定位增长最快的表空间/表；评估扩容或清理方案
- 风险等级: L1

### 6. DMBufferHitLow（缓冲区命中率低）
- 采集项: `SELECT * FROM V$BUFFERPOOL;` 计算命中率
- 阈值判定: 命中率 < 95%
- 校验方法: 二次采样确认；对比历史基线
- 诊断要点: 分析缓冲池配置；评估是否需要调整 BUFFER 参数
- 风险等级: L1

### 7. DMSessionHigh（会话数异常）
- 采集项: `SELECT STATUS$, COUNT(*) FROM V$SESSIONS GROUP BY STATUS$;`
- 阈值判定: 活跃会话数异常升高
- 校验方法: 按状态/用户分组确认
- 诊断要点: 定位异常会话来源；区分正常业务高峰 vs 异常
- 风险等级: L1

### 8. DMReplicationLag（数据守护主备延迟）
- 采集项: `SELECT * FROM V$RLOG;` / 数据守护监控视图
- 阈值判定: 主备同步延迟超过阈值
- 校验方法: 二次查询确认；检查归档日志连续性
- 诊断要点: 分析延迟原因（网络/归档/备库负载）；评估 RPO 风险
- 风险等级: L1

### 9. DMErrorLog（错误日志告警）
- 采集项: 查询 DM 错误日志 / `V$DM_INI` 相关配置
- 阈值判定: 日志出现 ERROR/严重错误
- 校验方法: 读取日志上下文确认
- 诊断要点: 定位错误类型（ORA 兼容错误/内部错误）；评估影响范围
- 风险等级: L1

## 差异化适配要点

- **达梦视图体系**：达梦使用 V$ 系列视图（V$SESSIONS/V$LOCK/V$SQLSTAT/V$BUFFERPOOL/V$DATAFILE），与 Oracle 相似但需用达梦专用视图
- **连接解析**：通过 `swissql connections list --db-type dm` 按名称/标签（env/role）解析达梦连接，可能多个实例需逐个校验
- **只读优先**：诊断一律只读；终止会话等变更操作需二次确认并标注风险等级
- **复用达梦技能库**：诊断阶段可引用 `db-dm-*` 系列技能（top-sql、slow-query-find、session-kill、security-audit 等）

## 可拓展说明

新增达梦告警类型时，按上述 schema 追加规则即可。新增其他数据库类型（如 OB、MySQL、Oracle）时，参照本技能与 `prom-alert-handling-ob` 创建对应处理技能，并在告警调度智能体中注册 category/component → 处理技能的映射。