---
name: "db-kingbase-ha-status-query"
description: "Kingbase高可用集群状态查询技能。核心能力：流复制状态与角色查询、LSN同步检查、WAL发送/接收状态、脑裂检测查询、归档状态检查。适用场景：高可用集群状态监控、流复制拓扑查询、脑裂检测、故障转移后状态确认。禁用场景：不执行故障转移操作、不修改集群配置。"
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
  - name: "ha_type"
    type: "string"
    required: false
    default: ""
    desc: "HA类型（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 高可用集群状态查询

---

## 〇、Kingbase配置文件命名说明

> ⚠️ **重要**: Kingbase配置文件命名与PostgreSQL不同！

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |
| 认证配置文件 | `sys_hba.conf` | ~~`pg_hba.conf`~~ |

```sql
-- 查询Kingbase数据目录和关键配置文件位置
SELECT name, setting FROM sys_settings
WHERE name IN ('data_directory', 'config_file', 'hba_file', 'ident_file');
```

> 主备库配置同步需注意: `kingbase.auto.conf`在备库包含`primary_conninfo`和`primary_slot_name`等关键参数。


> 本技能仅执行查询评估，用于查看Kingbase高可用集群运行状态，不含任何故障转移、切换或集群配置修改操作。本技能提供复制槽健康检查能力。

---

## 一、推理框架：HA状态检查链

```
用户需要高可用集群状态查询
    |
    v
[步骤1] 实例角色识别
    | 主库 / 备库 / 单实例
    v
[步骤2] 流复制状态采集
    | 主库 → 查看WAL发送状态
    | 备库 → 查看WAL接收状态
    v
[步骤3] LSN同步检查
    | 对比发送/接收LSN，计算延迟
    v
[步骤4] 脑裂检测
    | 多个主库 → 标记脑裂风险
    v
[步骤5] 输出HA状态报告（不修改集群配置）
```

---

## 二、流复制参数查询与建议（仅查询，不执行变更）

### 二.1 检查清单
[标准模板]

### 二.2 流复制参数微调

```sql
-- 查看当前流复制相关参数
SELECT name, setting, unit
FROM sys_settings
WHERE name IN ('wal_level', 'max_wal_senders', 'wal_keep_size', 'max_replication_slots');

-- 调整WAL保留大小（需重启生效，仅提供方案）
-- ALTER SYSTEM SET wal_keep_size = '1GB';
-- 需重启实例生效
```

### 二.3 复制超时调整

```sql
-- 查看当前复制超时参数
SELECT name, setting, unit
FROM sys_settings
WHERE name LIKE '%timeout%' AND name LIKE '%repl%';

-- 调整wal_sender_timeout（需重启生效，仅提供方案）
-- ALTER SYSTEM SET wal_sender_timeout = 60000;
-- 需重启实例生效
```

### 二.4 回滚说明

本技能为查询型（safe_level=query），仅对 wal_keep_size / wal_sender_timeout 等需重启生效的流复制参数提供查询与建议，不执行任何 ALTER SYSTEM 变更，故无回滚操作。上述参数实际调整须由DBA在变更工单 + 维护窗口（低峰期、可重启）流程中执行。

### 二.5 变更后验证
```sql
SELECT name, setting FROM sys_settings
WHERE name IN ('wal_level', 'max_wal_senders', 'wal_keep_size', 'wal_sender_timeout')
ORDER BY name;
```

---

## 三、实例角色查询

```sql
-- 查看当前实例是否处于恢复模式（备库返回true，主库返回false）
SELECT sys_is_in_recovery();

-- 查看当前WAL位置
SELECT sys_current_wal_lsn();

-- 查看最后接收/重放的WAL位置（备库）
SELECT sys_last_xact_replay_timestamp();
```

---

## 四、流复制状态查询

```sql
-- 在主库上查看WAL发送状态
SELECT client_addr,
       usename,
       application_name,
       state,
       sent_lsn,
       write_lsn,
       flush_lsn,
       replay_lsn,
       sys_wal_lsn_diff(sent_lsn, replay_lsn) AS replay_lag_bytes
FROM sys_stat_replication;

-- 在备库上查看WAL接收状态
SELECT conninfo,
       status,
       receive_start_lsn,
       received_lsn,
       latest_end_lsn,
       last_msg_send_time,
       last_msg_receipt_time
FROM sys_stat_wal_receiver;
```

---

## 五、LSN同步检查

```sql
-- 主库：查看所有备库的复制延迟（字节）
SELECT client_addr,
       application_name,
       state,
       sent_lsn,
       replay_lsn,
       sys_size_pretty(sys_wal_lsn_diff(sent_lsn, replay_lsn)) AS replay_lag
FROM sys_stat_replication;

-- 备库：查看接收延迟
SELECT sys_last_wal_receive_lsn() AS receive_lsn,
       sys_last_wal_replay_lsn() AS replay_lsn,
       sys_wal_lsn_diff(sys_last_wal_receive_lsn(), sys_last_wal_replay_lsn()) AS lag_bytes;
```

---

## 六、脑裂检测

```sql
-- 检查当前实例角色
SELECT sys_is_in_recovery() AS is_standby;

-- 脑裂检测逻辑（多主场景）
-- 若集群中多个节点sys_is_in_recovery()=false，则存在脑裂风险
-- 需通过外部工具或集群管理器确认

-- 查看复制槽状态
SELECT slot_name,
       plugin,
       slot_type,
       active,
       restart_lsn,
       confirmed_flush_lsn
FROM sys_replication_slots;
```

---



### 五点五、复制槽健康检查（增强）

> ✅ Kingbase V8R6 和 V9 均完全支持复制槽，是流复制备库保持WAL一致性的关键。

```sql
-- 1. 复制槽与备库关联诊断
SELECT s.slot_name,
       s.slot_type,
       s.plugin,
       s.active AS slot_active,
       s.restart_lsn,
       s.confirmed_flush_lsn,
       r.client_addr AS standby_ip,
       r.application_name AS standby_name,
       r.state AS replication_state,
       sys_wal_lsn_diff(sys_current_wal_lsn(), s.restart_lsn) AS restart_lag_bytes,
       sys_size_pretty(sys_wal_lsn_diff(sys_current_wal_lsn(), s.restart_lsn)) AS restart_lag_pretty
FROM sys_replication_slots s
LEFT JOIN sys_stat_replication r ON s.slot_name = r.application_name
ORDER BY s.slot_name;

-- 2. 未被使用的复制槽（可能导致WAL堆积）
SELECT slot_name, slot_type, active,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS lag_bytes
FROM sys_replication_slots
WHERE active = false
   OR NOT EXISTS (
       SELECT 1 FROM sys_stat_replication r WHERE r.application_name = sys_replication_slots.slot_name
   );

-- 3. 复制槽资源使用率
SHOW max_replication_slots;
SELECT count(*) AS used_slots,
       count(*) FILTER (WHERE active) AS active_slots,
       count(*) FILTER (WHERE NOT active) AS inactive_slots
FROM sys_replication_slots;
```

**常见问题提示**：
- 复制槽 `active=false` 但未删除 → WAL堆积风险，评估清理
- 复制槽 lag过大 → 备库消费滞后，检查备库性能
- 复制槽满 (`used_slots = max_replication_slots`) → 需调整`max_replication_slots`（需重启）

---

## 七、归档状态检查

```sql
-- 查看WAL归档状态
SELECT archived_count,
       last_archived_wal,
       last_archived_time,
       failed_count,
       last_failed_wal,
       last_failed_time,
       stats_reset
FROM sys_stat_archiver;

-- 查看归档相关配置
SELECT name, setting FROM sys_settings WHERE name LIKE 'archive%';
```

---

## 八、版本兼容性说明（V8R6 vs V9）

Kingbase V8R6 与 V9 版本在高可用相关系统视图上存在差异，HA状态查询时请注意：

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_wal_receiver 列 | received_lsn 等基础列 | written_lsn / flushed_lsn 等 | V9扩充了接收端统计列 |
| sys_stat_wal 视图 | 不存在 | 存在 | V9新增WAL统计视图 |
| sys_stat_statements 列名 | total_time / mean_time | total_exec_time / mean_exec_time | V9重命名了时间相关列 |
| sys_stat_replication 列 | 基础列 | 增强列 | V9增加了更多复制统计维度 |

**适配策略**：
- 备库WAL接收状态查询需检查 sys_stat_wal_receiver 列名差异
- V8R6 使用 received_lsn，V9 使用 written_lsn / flushed_lsn
- 主库复制状态查询（sys_stat_replication）两版本基本兼容
- 脑裂检测与归档状态查询逻辑两版本通用
- 版本差异导致单条查询失败时，标记该检查项为 unknown 继续其余检查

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

## 九、能力边界与关联技能定位

### 本技能定位
HA集群整体状态查询入口，关注集群整体健康（角色识别、多节点拓扑、脑裂检测、归档状态）。复制延迟仅做概览级查询，深度延迟诊断引导调用专项技能。

### 与关联技能的边界划分

#### 与 replica-delay-check 的边界

| 维度 | ha-status-query（本技能） | replica-delay-check |
|------|--------------------------|---------------------|
| 实例角色识别 | 核心能力 | 辅助信息 |
| 复制拓扑（多节点） | 核心能力 | 单通道视角 |
| 脑裂检测 | 核心能力 | 不涉及 |
| 归档状态 | 核心能力 | 辅助信息 |
| 延迟字节/时间计算 | 概览级 | 深度分析 |
| 延迟根因定位 | 引导调用专项 | 核心能力 |
| 复制槽状态 | 概览级 | 详细分析 |
| 主从切换/故障转移 | 不执行 | 不执行 |

### 异常/深度分析引导路径
- 当发现复制延迟异常时，建议调用【db-kingbase-replica-delay-check】做延迟深度诊断与根因定位
- 当需要集群整体健康概览（角色、拓扑、脑裂、归档）时，使用本技能
- 本技能不执行故障转移、主从切换、修改集群配置等操作

---

## 十、异常处理

- 若实例为单实例（无流复制），输出单实例状态，不报错。
- 若备库未连接，标记复制中断风险。
- 若查询执行失败，捕获异常并提示用户检查实例连接与权限，不向上抛出原始堆栈信息。
- 本技能安全等级为 query，仅执行查询评估，不执行故障转移、主从切换、修改集群配置等操作。

---

> 适用场景：高可用集群状态监控、流复制拓扑查询、脑裂检测、故障转移后状态确认
