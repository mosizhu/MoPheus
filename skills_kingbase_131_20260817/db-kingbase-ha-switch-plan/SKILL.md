---
name: "db-kingbase-ha-switch-plan"
description: "Kingbase主库切换预案生成技能。核心能力：覆盖计划内switchover与故障failover两种场景，产出前置检查（复制延迟/数据一致性）、提升步骤（pg_ctl promote）、应用连接切换（VIP/PgBouncer）、回滚方案。适用场景：计划内维护切换、故障紧急切换。禁用场景：不执行实际切换操作，仅产出切换预案。"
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

# Kingbase 主库切换预案

## 1. 技能概述

本技能用于生成Kingbase高可用集群的主库切换预案，覆盖计划内switchover与故障failover两种场景。

## 2. 切换类型对比

| 维度 | Switchover（计划内） | Failover（故障） |
|------|---------------------|-----------------|
| 触发条件 | 计划维护、版本升级 | 主库故障、不可恢复 |
| 数据一致性 | 完全一致 | 可能有数据丢失 |
| 原主库处理 | 降级为备库 | 重建或废弃 |
| 停机时间 | 30秒-2分钟 | 1-5分钟 |
| 回滚能力 | 可回滚 | 不可回滚 |

## 3. 前置检查

### 3.1 复制状态检查
```sql
-- 主库检查备库连接
SELECT application_name, client_addr, state, sync_state,
       sent_lsn, write_lsn, flush_lsn, replay_lsn,
       pg_wal_lsn_diff(sent_lsn, replay_lsn) AS lag_bytes,
       pg_wal_lsn_diff(sent_lsn, replay_lsn) / 1024 / 1024 AS lag_mb
FROM pg_stat_replication;

-- 备库检查同步状态
SELECT status, sender_host, sender_port, slot_name, latest_end_lsn,
       latest_end_time
FROM pg_stat_wal_receiver;

-- 检查复制延迟（备库执行）
SELECT now() - pg_last_xact_replay_timestamp() AS replay_lag;
```

### 3.2 数据一致性验证
```sql
-- 主备LSN对比
-- 主库
SELECT pg_current_wal_lsn() AS primary_lsn;
-- 备库
SELECT pg_last_wal_replay_lsn() AS standby_lsn;

-- 关键表行数比对
SELECT 'orders' AS tbl, count(*) FROM orders
UNION ALL
SELECT 'users', count(*) FROM users;
```

### 3.3 集群状态检查
```bash
# Patroni集群状态
patronictl list

# 检查etcd集群健康
etcdctl endpoint health --cluster

# 检查Patroni REST API
curl -s http://192.168.1.10:8008/health | jq .
```

## 4. Switchover方案（计划内切换）

### 4.1 Patroni方式
```bash
# 1. 前置检查
patronictl list
patronictl switchover kingbase_ha --candidate node2 --force

# 2. 验证切换结果
patronictl list
curl -s http://192.168.1.11:8008/cluster | jq .

# 3. 应用连接验证
psql -h 192.168.1.100 -p 54321 -U app_user -d appdb -c "SELECT inet_server_addr(), pg_is_in_recovery();"
```

### 4.2 手动方式
```bash
# 1. 暂停应用写入
kubectl scale deployment app --replicas=0

# 2. 确认备库同步完成（备库执行）
psql -c "SELECT pg_wal_replay_wait_for_lsn(pg_current_wal_lsn());"

# 3. 提升备库为主库（备库执行）
pg_ctl promote -D $PGDATA
# 或: SELECT pg_promote();

# 4. 重新配置原主库为备库
# 原主库执行
pg_ctl stop -D $PGDATA
# 编辑recovery配置
cat > $PGDATA/recovery.signal << EOF
EOF
cat >> $PGDATA/postgresql.auto.conf << EOF
primary_conninfo = 'host=192.168.1.11 port=54321 user=replicator'
restore_command = 'cp /archive/%f %p'
recovery_target_timeline = 'latest'
EOF
pg_ctl start -D $PGDATA

# 5. 切换VIP
ip addr del 192.168.1.100/32 dev eth0  # 原主库
ip addr add 192.168.1.100/32 dev eth0  # 新主库
arping -A -c 3 -I eth0 192.168.1.100

# 6. 恢复应用
kubectl scale deployment app --replicas=3
```

## 5. Failover方案（故障切换）

### 5.1 Patroni自动failover
```bash
# Patroni自动检测主库故障并执行failover
# 监控failover过程
watch -n 1 'patronictl list'

# 如果自动failover未触发，手动执行
patronictl failover kingbase_ha --candidate node2 --force
```

### 5.2 手动紧急failover
```bash
# 1. 确认主库不可用
pg_isready -h 192.168.1.10 -p 54321

# 2. 提升备库
pg_ctl promote -D $PGDATA
# 或: psql -c "SELECT pg_promote(wait => true, wait_seconds := 30);"

# 3. 更新应用连接配置
# 修改PgBouncer配置指向新主库
# 重启PgBouncer
systemctl restart pgbouncer

# 4. 处理原主库（恢复后重建为备库）
# 原主库恢复后执行pg_rewind
pg_rewind --target-pgdata=$PGDATA \
  --source-server="host=192.168.1.11 port=54321 user=replicator"
# 然后以备库模式启动
```

## 6. 应用连接切换方案

### 6.1 VIP切换
```bash
# 自动VIP切换（Patroni callback）
# patroni.yml中配置
callbacks:
  on_start: /etc/patroni/vip.sh
  on_stop: /etc/patroni/vip.sh
  on_role_change: /etc/patroni/vip.sh
```

### 6.2 PgBouncer重定向
```ini
# PgBouncer自动重连配置
[databases]
appdb = host=192.168.1.100 port=54321 dbname=appdb

[pgbouncer]
reload_pool = on
```

## 7. 回滚方案（仅Switchover）

```bash
# Switchover回滚步骤
# 1. 暂停应用写入
# 2. 确认新主库无增量数据（或可接受丢失）
# 3. 反向执行switchover
patronictl switchover kingbase_ha --candidate node1 --force
# 4. 恢复应用
```

## 8. 切换后验证

```sql
-- 验证新主库角色
SELECT pg_is_in_recovery();  -- 应返回false

-- 验证写入能力
CREATE TABLE IF NOT EXISTS switchover_test (id int, ts timestamp);
INSERT INTO switchover_test VALUES (1, now());
SELECT * FROM switchover_test;
DROP TABLE switchover_test;

-- 验证备库状态
SELECT application_name, state, sync_state
FROM pg_stat_replication;
```
