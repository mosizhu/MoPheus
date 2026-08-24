---
name: "db-kingbase-disaster-recovery"
description: "Kingbase灾难恢复方案技能。覆盖流复制故障恢复、PITR时间点恢复、备份恢复、跨机房容灾切换的完整方案与步骤。适用场景：主库故障灾难恢复；数据误删/误改的时间点恢复；跨机房容灾切换。禁用场景：不实际执行恢复操作；不修改集群配置；仅产出恢复方案与命令步骤"
version: "v1.0.0"
tags:
  - "db-ops"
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
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "数据库名称（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 灾难恢复方案

## 核心能力

覆盖流复制故障恢复、PITR时间点恢复、物理备份恢复、逻辑备份恢复、跨机房容灾切换的完整灾难恢复方案与步骤序列。

## 适用场景

- 主库故障灾难恢复
- 数据误删/误改的时间点恢复
- 跨机房容灾切换
- 灾备演练方案准备

## 禁用场景

- 不实际执行恢复操作
- 不修改集群配置
- 仅产出恢复方案与命令步骤

## 恢复方案矩阵

| 场景 | 方案 | RTO | RPO | 数据丢失 |
|------|------|-----|-----|---------|
| 主库宕机 | 备库提升为主 | 30-120s | 0-秒级 | 取决于同步模式 |
| 数据误删 | PITR恢复 | 30-120min | 0 | 恢复到误操作前 |
| 存储损坏 | 备份恢复 | 1-4h | 备份间隔 | 最后备份后数据 |
| 机房故障 | 跨机房切换 | 5-15min | 0-秒级 | 取决于同步模式 |
| 数据损坏 | 逻辑备份恢复 | 1-8h | 逻辑备份间隔 | 逻辑备份后数据 |

## 恢复查询参考

### 1. 流复制故障恢复

```sql
-- 检查备库状态
SELECT pg_is_in_recovery();
SELECT * FROM sys_stat_wal_receiver;
SELECT * FROM sys_stat_replication;

-- 提升备库为主库
-- sys_ctl promote -D $KINGBASE_DATA

-- 检查提升后状态
SELECT pg_is_in_recovery();
SELECT * FROM sys_stat_replication;
```

### 2. PITR时间点恢复

```sql
-- 前置检查：确认备份和归档日志可用
SELECT * FROM sys_stat_archiver;

-- 恢复配置（recovery.conf或kingbase.auto.conf）
-- restore_command = 'cp /archive/%f %p'
-- recovery_target_time = '2026-08-15 10:30:00'
-- recovery_target_action = 'promote'

-- 恢复步骤
-- 1. 停止Kingbase: sys_ctl stop -D $KINGBASE_DATA
-- 2. 恢复基础备份: rsync -av /backup/base/ $KINGBASE_DATA/
-- 3. 配置恢复目标: 编辑kingbase.auto.conf
-- 4. 创建recovery.signal: touch $KINGBASE_DATA/recovery.signal
-- 5. 启动Kingbase: sys_ctl start -D $KINGBASE_DATA
-- 6. 验证恢复: SELECT now(), pg_is_in_recovery();
```

### 3. 跨机房容灾切换

```sql
-- 切换前检查
SELECT * FROM sys_stat_replication;  -- 复制状态
SELECT pg_current_wal_lsn();  -- 当前LSN
SELECT pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) as lag_bytes
FROM sys_stat_replication;  -- 复制延迟

-- Patroni切换
-- patronictl switchover --cluster kingbase-cluster

-- 手动切换
-- 1. 确认备库已追平: SELECT pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) FROM sys_stat_replication;
-- 2. 主库切换: SELECT pg_switch_wal();
-- 3. 提升备库: sys_ctl promote -D $KINGBASE_DATA
-- 4. 应用重连
-- 5. 旧主库重建为备库
```

## 输出格式

恢复方案应包含：灾难场景识别、恢复方案选择、前置检查清单、恢复步骤序列、验证步骤、回退方案、业务影响评估。
