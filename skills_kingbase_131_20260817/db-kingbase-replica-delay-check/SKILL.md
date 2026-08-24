---
name: "db-kingbase-replica-delay-check"
description: "Kingbase复制延迟专项深度诊断技能。核心能力：查询复制通道状态、复制延迟深度分析、LSN位置与一致性、WAL发送/接收状态、复制槽详细分析、流复制配置。适用场景：复制延迟排查、延迟根因定位、LSN一致性检查、复制槽状态分析。禁用场景：不关注集群拓扑与脑裂检测（该能力属ha-status-query）、不执行主从切换。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 复制延迟专项深度诊断

---

## 〇、Kingbase配置文件与复制槽说明

> ⚠️ **重要**: Kingbase配置文件命名与PostgreSQL不同！

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |
| 认证配置文件 | `sys_hba.conf` | ~~`pg_hba.conf`~~ |

**备库复制槽激活关键配置**（在备库 `kingbase.auto.conf`）：

```ini
primary_conninfo = 'user=repl_user password=<密码> host=<主库IP> port=54321 application_name=standby01'
primary_slot_name = 'standby_slot_01'  # 关键：激活复制槽
```

> ✅ Kingbase V8R6 和 V9 均完全支持复制槽，备库复制槽是保证WAL不丢失的关键。


> 专注于Kingbase复制延迟的指标分析与根因定位。本技能不关注集群拓扑、脑裂检测等集群级问题（请使用 db-kingbase-ha-status-query）。支持可控轻量变更，包括复制超时参数微调与复制通道配置评估。

---

## 一、推理框架

```text
[用户请求]
    |
    +-- 查询复制状态? --> 执行 sys_stat_replication / sys_stat_wal_receiver
    +-- 查询复制延迟? --> 计算 LSN差值 / replay_lag（深度分析）
    +-- 查询WAL发送/接收状态? --> 执行 sys_stat_replication.sent_lsn vs replay_lsn
    +-- 查询LSN位置? --> 执行 sys_current_wal_lsn() / sys_last_xact_replay_timestamp()
    +-- 复制槽详细分析? --> 执行 sys_replication_slots 深度诊断
    +-- 延迟根因定位? --> 综合诊断视图 + 复制槽 + 配置分析
    +-- 复制超时参数调整? --> 进入"标准化轻量变更能力"
    +-- 复制通道启停控制? --> 进入"标准化轻量变更能力"
    +-- 集群拓扑/脑裂? --> 引导调用 db-kingbase-ha-status-query
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- 复制状态查询需区分主库（sys_stat_replication）与备库（sys_stat_wal_receiver）
- 复制延迟计算使用sys_wal_lsn_diff()函数计算LSN差值（字节级精确延迟）
- 本技能专注延迟深度分析，集群拓扑与脑裂检测请使用 ha-status-query
- 变更类请求（wal_sender_timeout、wal_receiver_timeout等）必须执行检查清单

## 二、标准化轻量变更能力

### 2.0 变更护栏（强制前置）

> ⚠️ 本技能含真实轻量变更能力（`ALTER SYSTEM SET ...` 参数调整，reload 生效），已不再属于纯查询范畴，故 `safe_level` 标注为 `modify`。所有变更必须满足以下护栏，否则禁止执行：

- **可追溯**：执行前必须记录参数原值（`SHOW` 当前值快照）、执行人、执行时间、业务上下文；变更命令与回滚命令成对留存。
- **可回滚**：每次变更须预先准备对应回滚语句（见 2.3），确认回滚路径畅通后再正式变更。
- **维护窗口低峰期**：仅允许在业务低峰期/维护窗口执行；执行前以 `SELECT count(*) FROM sys_stat_activity WHERE state='active';` 确认活跃连接处于低位。
- **影响评估**：主库参数（`wal_sender_timeout`）与备库参数（`wal_receiver_timeout`）须分别评估、分别执行；reload 轻量变更不重启实例，但仍须观察复制通道无抖动。
- **禁止项**：不执行主从切换（promote）、重建备库、修改 `synchronous_standby_names` 等高影响操作；严禁无 WHERE 变更、不出现 `DROP TABLE/DATABASE`、`TRUNCATE`、`GRANT superuser`、明文口令写入。

### 2.1 变更前检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 当前复制状态 | SELECT * FROM sys_stat_replication; / SELECT * FROM sys_stat_wal_receiver; | 复制通道正常 |
| 当前延迟 | sys_wal_lsn_diff() 计算 | 记录当前延迟基线 |
| 当前超时配置 | SHOW wal_sender_timeout; SHOW wal_receiver_timeout; | 记录当前值 |
| 业务低峰期确认 | SELECT count(*) FROM sys_stat_activity WHERE state='active'; | 活跃连接数低 |

### 2.2 允许的轻量变更操作

**变更1：复制超时参数微调**
```sql
-- 调整WAL发送超时（主库参数，需reload生效）
ALTER SYSTEM SET wal_sender_timeout = '30s';
SELECT sys_reload_conf();

-- 调整WAL接收超时（备库参数，需reload生效）
ALTER SYSTEM SET wal_receiver_timeout = '30s';
SELECT sys_reload_conf();

-- 调整WAL接收连接重试间隔
ALTER SYSTEM SET wal_receiver_status_interval = '5s';
SELECT sys_reload_conf();
```

**变更2：复制通道启停控制**
```sql
-- 查询复制槽状态（用于评估启停影响）
SELECT slot_name, plugin, slot_type, database, active, restart_lsn
FROM sys_replication_slots;

-- 注意：复制通道的物理启停（如sys_ctl promote、sys_basebackup）不在本技能范围内
-- 此处仅支持配置层面的启停准备评估与参数调整
```

### 2.3 回滚方案

**回滚1：复制超时参数回滚**
```sql
-- 恢复WAL发送超时
ALTER SYSTEM SET wal_sender_timeout = '<原值>';
-- 恢复WAL接收超时
ALTER SYSTEM SET wal_receiver_timeout = '<原值>';
-- 恢复WAL接收状态报告间隔
ALTER SYSTEM SET wal_receiver_status_interval = '<原值>';
SELECT sys_reload_conf();
```

**回滚2：复制通道不可回滚**
> 注：复制通道的物理启停操作不在本技能范围内，配置层面调整可通过上述参数回滚恢复。

### 2.4 变更后验证

| 验证项 | 验证SQL | 预期结果 |
|--------|--------|---------|
| 参数是否生效 | SHOW wal_sender_timeout; SHOW wal_receiver_timeout; | 显示新值 |
| 配置重载状态 | SELECT sys_reload_conf(); | 返回true |
| 复制通道状态 | SELECT * FROM sys_stat_replication; / sys_stat_wal_receiver; | 状态正常，无断开 |
| 复制延迟 | sys_wal_lsn_diff() 计算 | 延迟在预期范围内 |

## 三、查询/操作SQL章节

### 3.1 主库复制状态查询（sys_stat_replication）

```sql
-- 查询主库所有复制连接状态
SELECT pid, usename, application_name, client_addr, client_hostname,
       state, sent_lsn, write_lsn, flush_lsn, replay_lsn,
       sys_wal_lsn_diff(sent_lsn, replay_lsn) as replay_lag_bytes,
       sys_wal_lsn_diff(sent_lsn, flush_lsn) as flush_lag_bytes,
       reply_time
FROM sys_stat_replication;

-- 查询复制延迟（字节与大致时间估算）
SELECT client_addr, application_name, state,
       sys_wal_lsn_diff(sent_lsn, replay_lsn) as replay_lag_bytes,
       sys_size_pretty(sys_wal_lsn_diff(sent_lsn, replay_lsn)) as replay_lag_pretty,
       sys_wal_lsn_diff(sent_lsn, flush_lsn) as flush_lag_bytes,
       sys_wal_lsn_diff(flush_lsn, replay_lsn) as replay_flush_lag_bytes
FROM sys_stat_replication
ORDER BY replay_lag_bytes DESC;

-- 查询复制槽状态
SELECT slot_name, plugin, slot_type, database,
       active, restart_lsn, confirmed_flush_lsn,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) as wal_lag_bytes,
       sys_size_pretty(sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn)) as wal_lag_pretty
FROM sys_replication_slots;
```

### 3.2 备库接收状态查询（sys_stat_wal_receiver）

```sql
-- 查询备库WAL接收状态
SELECT pid, status, receive_start_lsn, receive_start_tli,
       written_lsn, flushed_lsn, received_tli,
       last_msg_send_time, last_msg_receipt_time,
       latest_end_lsn, latest_end_time,
       conninfo
FROM sys_stat_wal_receiver;

-- 查询备库接收延迟（相对于最新WAL）
SELECT status, written_lsn, flushed_lsn,
       sys_wal_lsn_diff(flushed_lsn, written_lsn) as unflushed_bytes,
       last_msg_receipt_time, latest_end_time
FROM sys_stat_wal_receiver;
```

### 3.3 LSN位置与一致性查询

```sql
-- 查询当前WAL位置（主库）
SELECT sys_current_wal_lsn();

-- 查询当前WAL文件名
SELECT sys_walfile_name(sys_current_wal_lsn());

-- 查询备库最后回放的事务时间戳
SELECT sys_last_xact_replay_timestamp();

-- 查询备库回放延迟时间（估算）
SELECT current_timestamp - sys_last_xact_replay_timestamp() as replay_delay_interval
WHERE sys_is_in_recovery();

-- 查询当前是否为恢复模式（备库返回true）
SELECT sys_is_in_recovery();
```

### 3.4 复制配置参数查询

```sql
-- 查询流复制相关参数
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE 'wal_%'
   OR name LIKE 'max_wal_senders%'
   OR name LIKE 'max_replication_slots%'
   OR name LIKE 'hot_standby%'
   OR name LIKE 'synchronous%'
ORDER BY name;

-- 查询关键复制参数值
SHOW max_wal_senders;
SHOW max_replication_slots;
SHOW wal_level;
SHOW hot_standby;
SHOW synchronous_commit;
SHOW synchronous_standby_names;
```

### 3.5 复制延迟综合诊断

```sql
-- 主库：综合复制延迟诊断视图
SELECT r.client_addr, r.application_name, r.state,
       r.sent_lsn, r.replay_lsn,
       sys_wal_lsn_diff(r.sent_lsn, r.replay_lsn) as replay_lag_bytes,
       sys_size_pretty(sys_wal_lsn_diff(r.sent_lsn, r.replay_lsn)) as replay_lag_pretty,
       r.reply_time,
       s.slot_name, s.active as slot_active
FROM sys_stat_replication r
LEFT JOIN sys_replication_slots s ON r.application_name = s.slot_name
ORDER BY replay_lag_bytes DESC;

-- 备库：回放进度与延迟
SELECT sys_is_in_recovery() as is_standby,
       sys_last_xact_replay_timestamp() as last_replay_time,
       current_timestamp - sys_last_xact_replay_timestamp() as replay_delay,
       (SELECT flushed_lsn FROM sys_stat_wal_receiver) as flushed_lsn;
```

### 3.6 数据库级统计（复制相关）

```sql
-- 查询各数据库统计（可用于对比主备）
SELECT datname, numbackends, xact_commit, xact_rollback,
       blks_read, blks_hit,
       tup_returned, tup_fetched, tup_inserted, tup_updated, tup_deleted,
       conflicts, temp_files, temp_bytes, deadlocks,
       stats_reset
FROM sys_stat_database
WHERE datname IS NOT NULL
ORDER BY xact_commit DESC;
```

## 四、版本兼容性说明（V8R6 vs V9）

Kingbase V8R6 与 V9 版本在复制相关系统视图上存在差异，复制延迟检查时请注意：

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_wal_receiver 列 | received_lsn 等基础列 | written_lsn / flushed_lsn 等 | V9扩充了接收端统计列 |
| sys_stat_replication 列 | 基础列 | 新增更多统计列 | V9增强了发送端统计 |
| sys_stat_wal 视图 | 不存在 | 存在 | V9新增WAL统计视图 |
| sys_stat_statements 列名 | total_time / mean_time | total_exec_time / mean_exec_time | V9重命名了时间相关列 |

**适配策略**：
- 查询 sys_stat_wal_receiver 前先检查列名，V8R6可能使用 received_lsn 而V9使用 written_lsn / flushed_lsn
- 主库复制状态查询（sys_stat_replication）两版本基本兼容
- sys_stat_wal 仅在V9可用，V8R6需通过其他方式估算WAL状态
- 复制延迟计算函数 sys_wal_lsn_diff() 两版本通用

**版本检测SQL**：
```sql
-- 获取Kingbase版本
SELECT version();

-- 检查sys_stat_wal_receiver列名
SELECT column_name 
FROM information_schema.columns 
WHERE table_name = 'sys_stat_wal_receiver'
ORDER BY column_name;
```

## 五、能力边界与关联技能定位

### 本技能定位
复制延迟专项深度诊断技能，专注于复制延迟的指标分析、根因定位与复制槽详细分析。不关注集群拓扑、脑裂检测等集群级问题。

### 与关联技能的边界划分

#### 与 ha-status-query 的边界

| 维度 | 本技能（replica-delay-check） | ha-status-query |
|------|------------------------------|-----------------|
| 实例角色识别 | 辅助信息 | 核心能力 |
| 复制拓扑（多节点） | 单通道视角 | 核心能力 |
| 脑裂检测 | 不涉及 | 核心能力 |
| 归档状态 | 辅助信息 | 核心能力 |
| 延迟字节/时间计算 | 深度分析 | 概览级 |
| 延迟根因定位 | 核心能力 | 引导调用专项 |
| 复制槽状态 | 详细分析 | 概览级 |
| 主从切换/故障转移 | 不执行 | 不执行 |

### 异常/深度分析引导路径
- 当需要集群整体健康概览（角色、拓扑、脑裂、归档）时，建议调用【db-kingbase-ha-status-query】
- 当发现复制延迟异常需要深度分析与根因定位时，使用本技能
- 本技能不执行主从切换（promote）、重建备库等高影响操作

---

## 六、推理总结

本技能聚焦Kingbase主从复制状态与延迟查询。核心覆盖维度：
- 主库复制通道：sys_stat_replication提供sent_lsn / replay_lsn / state
- 备库接收状态：sys_stat_wal_receiver提供written_lsn / flushed_lsn
- 复制延迟：sys_wal_lsn_diff()计算LSN差值（字节级精确延迟）
- 复制槽：sys_replication_slots提供restart_lsn与active状态
- 恢复模式：sys_is_in_recovery() / sys_last_xact_replay_timestamp()

变更能力严格限制为：
1. 复制超时参数微调（wal_sender_timeout、wal_receiver_timeout，reload生效）
2. 复制通道配置评估（状态查询与启停影响分析，不执行实际启停）

禁止执行主从切换（promote）、重建备库、修改synchronous_standby_names等高影响操作。
