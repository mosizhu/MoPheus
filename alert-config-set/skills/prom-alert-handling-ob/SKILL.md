# prom-alert-handling-ob

OB（OceanBase）数据库 Prometheus 告警处理规则。定义 OceanBase 数据库告警触发后的采集项、阈值判定、真实性校验方法与诊断要点，供告警调度智能体在降噪、真实性校验、诊断阶段引用。

---
name: prom-alert-handling-ob
description: OB（OceanBase）数据库 Prometheus 告警处理规则。定义 OceanBase 数据库告警触发后的采集项、阈值判定、真实性校验方法与诊断要点，供告警调度智能体在降噪、真实性校验、诊断阶段引用。
---

# OB（OceanBase）数据库告警处理规则

## 适用范围

本技能定义 OB（OceanBase）数据库（category=database，component=ob/oceanbase）的 Prometheus 告警处理规则。供告警调度智能体在**多层级降噪**、**告警真实性校验**、**诊断**阶段引用。

## 数据采集方式

OceanBase 兼容 MySQL/Oracle 协议，通过 `swissql exec --profile-id <id> "<sql>"` 查询系统视图。OB 连接在平台中可能注册为 `db_type=mysql`（MySQL 租户）或 `db_type=oracle`（Oracle 租户），通过 `swissql connections list` 按名称/标签（如 role=ob-sys、oceanbase）解析。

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

### 1. OBInstanceDown（实例/集群不可达）
- 采集项: `SELECT * FROM GV$OB_SERVERS;`；连接测试
- 阈值判定: observer 进程不可达或集群状态异常持续 ≥ 2 分钟
- 校验方法: 重试连接；`swissql connections test <profile-id>`；检查 OBServer 进程与主机
- 诊断要点: 区分 observer 宕机 vs 网络分区 vs 租户资源不足；检查 OBServer 日志
- 风险等级: L1（诊断）/ L3（若需重启 observer）

### 2. OBConnectionHigh（连接数过高）
- 采集项: `SELECT COUNT(*) FROM GV$OB_PROCESSLIST;` 对比租户连接上限
- 阈值判定: 当前连接数 ≥ 上限的 85%
- 校验方法: 二次查询确认；按租户/用户分组统计
- 诊断要点: 定位连接来源；检查连接泄漏；评估租户资源
- 风险等级: L1

### 3. OBSlowQuery（慢查询）
- 采集项: `SELECT * FROM GV$OB_SQL_AUDIT WHERE ELAPSED_TIME > 阈值;`（参考 db-oracle-monitor-realtime 等技能）
- 阈值判定: 存在单条耗时超过阈值（如 5s）的 SQL
- 校验方法: 查询执行计划；确认是否持续出现
- 诊断要点: 定位慢 SQL；分析执行计划（全表扫描/缺索引/计划缓存失效）；评估优化方案
- 风险等级: L1

### 4. OBLockWait（锁等待）
- 采集项: `SELECT * FROM GV$OB_LOCKS;` / `GV$OB_TRANSACTION_PARTICIPANTS;`
- 阈值判定: 存在锁等待会话持续超过阈值
- 校验方法: 查询锁等待链；确认阻塞源事务
- 诊断要点: 定位阻塞事务与等待会话；分析长事务未提交原因；评估是否需终止（L2，需确认）
- 风险等级: L1（诊断）/ L2（终止事务，需确认）

### 5. OBDiskUsageHigh（磁盘/表空间使用率高）
- 采集项: `SELECT * FROM GV$OB_DATA_FILES;` / `GV$OB_TABLESPACES;`
- 阈值判定: 表空间/数据文件使用率 ≥ 85%
- 校验方法: 二次查询确认；检查各租户增长趋势
- 诊断要点: 定位增长最快的租户/表；评估扩容或清理方案
- 风险等级: L1

### 6. OBMemStoreHigh（内存/转储异常）
- 采集项: `SELECT * FROM GV$OB_MEMSTORE;` / `GV$OB_SERVER_MEMORY;`
- 阈值判定: memstore 使用率过高或内存分配异常
- 校验方法: 二次采样确认；检查转储（major/minor freeze）状态
- 诊断要点: 分析内存分配；检查转储是否卡住；评估租户内存配置
- 风险等级: L1

### 7. OBSessionHigh（会话数异常）
- 采集项: `SELECT COUNT(*) FROM GV$OB_PROCESSLIST GROUP BY STATE;`
- 阈值判定: 活跃会话数异常升高
- 校验方法: 按状态/租户分组确认
- 诊断要点: 定位异常会话来源；区分业务高峰 vs 异常
- 风险等级: L1

### 8. OBReplicationLag（副本同步延迟）
- 采集项: `SELECT * FROM GV$OB_LOG_STAT;` / 副本同步监控视图
- 阈值判定: 副本同步延迟超过阈值
- 校验方法: 二次查询确认；检查日志流状态
- 诊断要点: 分析延迟原因（网络/磁盘/observer 负载）；评估数据安全风险
- 风险等级: L1

### 9. OBCPUHigh（CPU 使用率高）
- 采集项: `SELECT * FROM GV$OB_SERVERS;` 中 CPU 使用率
- 阈值判定: observer CPU 使用率持续 ≥ 90%
- 校验方法: 二次采样确认；对比各 observer 节点
- 诊断要点: 定位高 CPU 的 observer/租户；分析 SQL 负载；评估扩容
- 风险等级: L1

## 差异化适配要点

- **租户体系**：OB 是多租户架构，告警需定位到具体租户（sys 租户 vs 业务租户），诊断时区分租户维度
- **连接解析**：OB 连接可能注册为 mysql 或 oracle 类型，通过名称/标签（role=ob-sys、oceanbase）解析，可能多个租户需逐个校验
- **转储/合并**：OB 特有的 major/minor freeze 机制，内存与磁盘告警需结合转储状态判断
- **只读优先**：诊断一律只读；终止事务等变更操作需二次确认并标注风险等级

## 可拓展说明

新增 OB 告警类型时，按上述 schema 追加规则即可。新增其他数据库类型时，参照本技能与 `prom-alert-handling-dm` 创建对应处理技能，并在告警调度智能体中注册 category/component → 处理技能的映射。