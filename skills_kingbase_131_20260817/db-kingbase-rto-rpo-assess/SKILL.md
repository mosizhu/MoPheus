---
name: "db-kingbase-rto-rpo-assess"
description: "Kingbase RTO/RPO量化评估技能。核心能力：评估RTO（恢复时间目标：故障检测+切换+验证）与RPO（数据丢失：复制延迟+备份频率），产出差距分析与SLA校验结论。适用场景：评估数据库高可用/容灾架构的RTO/RPO是否达标、输出量化差距分析与SLA校验结论。禁用场景：不执行切换、不修改架构、不实际演练。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "sla_rto_sec"
    type: "integer"
    required: false
    default: 300
    desc: "SLA要求的RTO（秒）"
  - name: "sla_rpo_sec"
    type: "integer"
    required: false
    default: 0
    desc: "SLA要求的RPO（秒，0=零丢失）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase RTO/RPO 量化评估

> 量化评估Kingbase高可用/容灾架构的RTO（恢复时间目标）与RPO（恢复点目标），产出差距分析与SLA校验结论。不执行切换、不修改架构、不实际演练。

---

## 一、RTO/RPO评估推理框架

```
需要评估RTO/RPO
        |
    收集架构信息
    /           \
  RTO评估         RPO评估
  |               |
  故障检测时间     复制模式分析
  + 切换时间       + 备份频率
  + 验证时间       + WAL保留策略
  |               |
  RTO总量        RPO总量
  |               |
  对比SLA要求     对比SLA要求
  |               |
  差距分析        差距分析
  |               |
  输出优化建议
```

### 1.1 RTO/RPO评估维度矩阵

| 维度 | RTO影响 | RPO影响 | 评估方法 |
|------|---------|---------|----------|
| 故障检测时间 | 探测间隔+确认时间 | - | 监控告警配置 |
| 主备切换时间 | 切换+应用重连 | 切换时丢失数据 | 架构类型评估 |
| 数据验证时间 | 一致性校验 | - | 校验方案评估 |
| 复制模式 | - | 同步=0/异步=延迟 | sys_stat_replication |
| 备份频率 | - | 全量+增量间隔 | 备份策略查询 |
| WAL保留 | - | WAL可用时长 | wal_keep_size评估 |

---

## 二、RTO评估

### 2.1 RTO组成模型

```
RTO = 故障检测时间 + 切换决策时间 + 主备切换时间 + 应用重连时间 + 数据验证时间

故障检测时间 = 监控探测间隔 + 告警确认时间（通常30s-2min）
切换决策时间 = 仲裁判断时间（通常10-30s）
主备切换时间 = promote时间 + 连接切换时间（通常10-60s）
应用重连时间 = 连接池重连 + 会话恢复（通常10-30s）
数据验证时间 = 一致性校验（通常1-5min）
```

### 2.2 故障检测评估

```sql
-- 检查监控相关配置
SELECT name, setting, short_desc
FROM sys_settings
WHERE name IN ('statement_timeout', 'tcp_keepalive_idle', 'wal_sender_timeout', 'wal_receiver_timeout')
ORDER BY name;

-- 检查Patroni/repmgr配置（如有）
-- 文件位置通常在/etc/patroni/patroni.yml或/etc/repmgr.conf
```

### 2.3 切换时间评估

```sql
-- 检查恢复相关参数
SELECT
    name, setting, context, short_desc
FROM sys_settings
WHERE name IN (
    'recovery_target_timeline',
    'recovery_min_apply_delay',
    'checkpoint_timeout',
    'max_wal_size',
    'archive_timeout'
)
ORDER BY name;

-- 检查是否有Standby节点
SELECT
    application_name,
    client_addr,
    state,
    sync_state,
    sent_lsn - replay_lsn AS lag_bytes
FROM sys_stat_replication;
```

### 2.4 RTO评估结果

| RTO组成 | 预估时间 | 占比 | 优化方向 |
|---------|----------|------|----------|
| 故障检测 | 60s | 20% | 缩短探测间隔 |
| 切换决策 | 15s | 5% | 自动化切换 |
| 主备切换 | 30s | 10% | 提升备库性能 |
| 应用重连 | 10s | 3% | 连接池优化 |
| 数据验证 | 180s | 60% | 异步验证 |
| **合计RTO** | **295s** | 100% | - |

---

## 三、RPO评估

### 3.1 RPO组成模型

```
RPO = 复制延迟（同步模式=0，异步模式=复制延迟秒数）

同步模式(synchronous_commit=on + synchronous_standby_names):
  RPO = 0（零数据丢失）

异步模式:
  RPO = 复制延迟秒数（取决于网络延迟和备库恢复速度）
  RPO_备份 = 备份间隔（如每小时增量备份则最大RPO=1小时）
```

### 3.2 复制延迟评估

```sql
-- 检查复制延迟
SELECT
    application_name,
    client_addr,
    state,
    sync_state,
    sent_lsn,
    write_lsn,
    flush_lsn,
    replay_lsn,
    sys_wal_lsn_diff(sent_lsn, replay_lsn) AS lag_bytes,
    now() - sys_last_replay_time AS lag_seconds
FROM sys_stat_replication;

-- 检查同步提交配置
SHOW synchronous_commit;
SHOW synchronous_standby_names;

-- 检查WAL保留
SHOW wal_keep_size;
SHOW max_wal_size;
SHOW archive_timeout;
```

### 3.3 备份频率评估

```sql
-- 检查备份相关配置
SELECT name, setting, short_desc
FROM sys_settings
WHERE name IN ('archive_mode', 'archive_command', 'archive_timeout')
ORDER BY name;

-- 检查WAL归档状态
SELECT * FROM sys_stat_archiver;

-- 评估备份频率对RPO的影响
-- 如archive_timeout=60s，则WAL归档间隔最大60s
-- RPO_备份 = max(WAL归档间隔, 增量备份间隔)
```

### 3.4 RPO评估结果

| RPO来源 | 预估时间 | 优化方向 |
|---------|----------|----------|
| 复制延迟（同步） | 0s | - |
| 复制延迟（异步） | 1-30s | 提升网络/备库性能 |
| WAL归档间隔 | 60s | 缩短archive_timeout |
| 增量备份间隔 | 3600s | 增加备份频率 |
| **RPO（同步）** | **0s** | - |
| **RPO（异步）** | **30s-60s** | 转同步模式 |

---

## 四、SLA差距分析

### 4.1 SLA校验矩阵

| 指标 | SLA要求 | 实际评估 | 差距 | 是否达标 |
|------|---------|----------|------|----------|
| RTO | {sla_rto_sec}s | {assessed_rto}s | {gap}s | 是/否 |
| RPO | {sla_rpo_sec}s | {assessed_rpo}s | {gap}s | 是/否 |

### 4.2 优化建议

```
如RTO不达标：
1. 缩短故障检测时间（减小探测间隔，自动化告警）
2. 自动化故障切换（Patroni/repmgr自动failover）
3. 减少数据验证时间（异步验证或抽样验证）
4. 优化应用重连机制（连接池快速重连）

如RPO不达标：
1. 从异步复制切换为同步复制
2. 缩短WAL归档间隔（archive_timeout）
3. 增加增量备份频率
4. 增大wal_keep_size防止WAL被覆盖
```

---

## 五、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-rto-rpo-assess:
- "RTO" / "RPO" / "恢复时间" / "恢复点"
- "容灾评估" / "SLA达标" / "SLA校验"
- "数据丢失" / "零丢失" / "同步复制"
- "容灾演练" / "可用性评估" / "差距分析"
```
