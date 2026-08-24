---
name: "db-kingbase-arch-design-advisor"
description: "Kingbase集群架构设计与技术选型顾问技能。依据业务规模、SLA等级、预估QPS与数据量，给出架构设计（流复制主备/repmgr/Patroni兼容）与技术选型建议。包含repmgr vs Patroni对比、同步模式选择、RPO/RTO分析。注意Kingbase使用sys_前缀系统视图。适用场景：日常运维与故障排查中对应场景的查询/分析与方案输出。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
version: "v1.0.0"
tags:
  - "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标Kingbase实例地址"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---

# Kingbase 集群架构设计与技术选型顾问

## 一、架构选型决策矩阵

| 架构方案 | RTO | RPO | 适用场景 | 复杂度 | 说明 |
|---------|-----|-----|---------|--------|------|
| 单实例+定时备份 | 数小时 | 数小时 | 开发/测试/小型业务 | 低 | 最简单 |
| 流复制主备（同步） | <30s | 0 | 核心OLTP | 中 | 原生流复制 |
| 流复制主备（异步） | <60s | 秒级 | 读扩展/容灾 | 中 | 1主多备 |
| repmgr管理 | <60s | 0/秒级 | 自动故障转移 | 中高 | 集群管理工具 |
| Patroni兼容方案 | <30s | 0/秒级 | 自动HA+Docker | 高 | etcd/ZooKeeper仲裁 |
| 读写分离中间件 | N/A | N/A | 读负载分担 | 中高 | 需额外组件 |

## 二、repmgr vs Patroni 对比分析

| 维度 | repmgr | Patroni（兼容方案） |
|------|--------|-------------------|
| 定位 | 流复制集群管理工具 | 自动HA管理框架 |
| 仲裁机制 | witness节点/共识投票 | etcd/ZooKeeper/Consul |
| 故障检测 | 心跳+witness | DCS心跳（秒级） |
| 自动故障转移 | 支持（repmgrd守护进程） | 支持（Patroni守护进程） |
| 配置管理 | repmgr.conf | YAML配置+DCS动态更新 |
| 集群成员管理 | repmgr primary/standby register | DCS自动注册 |
| 脑裂防护 | witness+quorum | DCS强一致性保证 |
|级联复制 | 支持 | 支持 |
| 切换模式 | switchover/failover | 自动failover+手动switchover |
| 适用规模 | 中小规模（<10节点） | 大规模（多集群） |
| 学习曲线 | 较低 | 较高 |

### 系统视图查询

```sql
-- 查看当前实例版本与运行模式
SELECT version();
SHOW data_directory;
SHOW config_file;

-- 查看流复制状态（使用sys_前缀视图）
SELECT application_name,
       client_addr,
       state,
       sync_state,
       sent_lsn,
       write_lsn,
       flush_lsn,
       replay_lsn,
       write_lag,
       flush_lag,
       replay_lag
FROM sys_stat_replication;

-- 查看当前复制配置
SELECT name, setting, context
FROM sys_settings
WHERE name IN ('synchronous_standby_names', 'wal_level', 'max_wal_senders',
               'max_replication_slots', 'hot_standby', 'hot_standby_feedback');
```

## 三、同步模式选择

| 同步模式 | 配置 | RPO | 性能影响 | 适用场景 |
|---------|------|-----|---------|---------|
| 异步 | `synchronous_commit = off` 或不配置同步备库 | 秒级 | 无 | 容灾/报表 |
| 本地同步 | `synchronous_commit = local` | 0(本地WAL) | 低 | 单机安全 |
| 远程写 | `synchronous_commit = remote_write` | 极低 | 中 | 近似零RPO |
| 远程刷盘 | `synchronous_commit = remote_flush` | 0 | 高 | 核心交易 |
| 远程应用 | `synchronous_commit = remote_apply` | 0(备库可读一致) | 最高 | 读一致性要求高 |

### 同步模式配置参考

```sql
-- kingbase.conf 同步模式配置
-- synchronous_standby_names: 指定同步备库名称
-- 方式1: 单备库同步
ALTER SYSTEM SET synchronous_standby_names = 'standby01';
-- 方式2: 多备库，至少1个同步
ALTER SYSTEM SET synchronous_standby_names = 'ANY 1 (standby01, standby02)';
-- 方式3: 优先级模式，首选standby01
ALTER SYSTEM SET synchronous_standby_names = 'FIRST 1 (standby01, standby02)';

-- 同步提交级别
ALTER SYSTEM SET synchronous_commit = remote_flush;

-- 重新加载配置
SELECT sys_reload_conf();

-- 验证配置
SHOW synchronous_standby_names;
SHOW synchronous_commit;
```

## 四、RPO/RTO 量化分析

### 4.1 RTO 构成

| 阶段 | 说明 | repmgr预估 | Patroni预估 |
|------|------|-----------|------------|
| 故障检测 | 心跳超时/DCS租约超时 | 10-30s | 5-15s |
| 选举/共识 | 仲裁投票/DCS锁竞争 | 5-10s | 3-5s |
| 提升主库 | promote操作 | 3-10s | 3-10s |
| 应用重连 | VIP切换/DNS更新+重试 | 5-30s | 5-30s |
| 业务验证 | 应用功能验证 | 1-5min | 1-5min |
| **总计** | | **<1-5min** | **<30s-3min** |

### 4.2 RPO 构成

```sql
-- 查看复制延迟（主库执行）
SELECT application_name,
       client_addr,
       state,
       sync_state,
       sys_wal_lsn_diff(sys_current_wal_lsn(), replay_lsn) AS lag_bytes,
       write_lag,
       flush_lag,
       replay_lag
FROM sys_stat_replication;

-- 查看备库接收/应用状态（备库执行）
SELECT status,
       receive_start_lsn,
       receive_start_tli,
       written_lsn,
       flushed_lsn,
       received_tli,
       last_msg_send_time,
       last_msg_receipt_time,
       latest_end_lsn,
       latest_end_time,
       EXTRACT(EPOCH FROM (now() - latest_end_time)) AS lag_seconds
FROM sys_stat_wal_receiver;

-- 查看复制槽状态
SELECT slot_name,
       plugin,
       slot_type,
       active,
       restart_lsn,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS retained_bytes
FROM sys_replication_slots;
```

## 五、架构决策流程

1. **判断SLA要求**：RPO=0 → 同步流复制；RPO秒级可接受 → 异步流复制
2. **判断HA需求**：需自动故障转移 → repmgr/Patroni；手动转移即可 → 原生流复制
3. **判断规模**：单集群<10节点 → repmgr；多集群/容器化 → Patroni
4. **判断读负载**：读密集型 → 1主多备+读路由；无读分离 → 1主1备
5. **判断仲裁条件**：有witness/etcd条件 → 对应方案；无 → 简单流复制+手动转移

## 六、典型架构推荐

### 6.1 金融核心交易（RPO=0, RTO<30s）
- 1主2备（1同步+1异步）+ witness节点
- repmgr + witness仲裁
- VIP自动切换 + 连接池

### 6.2 电商中台（RPO<5s, RTO<1min）
- 1主2备（异步）+ 读负载分担
- repmgr自动故障转移
- 应用层读写分离路由

### 6.3 中小业务（RPO<30min, RTO<30min）
- 1主1备（异步流复制）
- 手动故障转移
- 定时全量+增量备份
