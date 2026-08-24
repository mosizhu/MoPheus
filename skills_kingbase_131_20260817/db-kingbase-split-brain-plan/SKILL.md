---
name: "db-kingbase-split-brain-plan"
description: "Kingbase高可用脑裂防护方案技能。覆盖quorum判定、witness/etcd仲裁节点设计、repmgr/Patroni防脑裂机制、fencing决策，产出防护方案与决策步骤。注意Kingbase使用sys_前缀系统视图。适用场景：日常运维与故障排查中对应场景的查询/分析与方案输出。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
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

# Kingbase 高可用脑裂防护方案

## 一、脑裂风险场景

| 场景 | 触发条件 | 后果 | 概率 |
|------|---------|------|------|
| 网络分区 | 节点间网络断开 | 多节点各自成为PRIMARY | 中 |
| 仲裁丢失 | 少数派节点无法获多数票 | 集群停止服务 | 低 |
| Witness故障 | 见证节点不可用 | 仲裁脆弱，易触发脑裂 | 中 |
| repmgrd崩溃 | 守护进程异常 | 故障转移失效或误触发 | 低 |
| 强制提升 | 在分区状态下手动promote | 数据发散 | 高 |

## 二、Quorum 仲裁设计

### 2.1 仲裁模式对比

| 仲裁模式 | 机制 | 适用架构 | 优点 | 缺点 |
|---------|------|---------|------|------|
| repmgr witness | 独立witness节点投票 | repmgr | 简单易用 | witness单点 |
| etcd | 分布式KV共识 | Patroni | 强一致性 | 需维护etcd集群 |
| ZooKeeper | 分布式协调 | Patroni | 成熟稳定 | 较重 |
| Consul | 服务发现+健康检查 | Patroni | 多功能 | 较复杂 |

### 2.2 repmgr Witness 配置

```ini
# repmgr.conf (witness节点)
node_id=99
node_name='witness'
conninfo='host=witness_ip port=54321 user=repmgr dbname=repmgr connect_timeout=2'
data_directory='/data/kingbase/witness'
replication_type='physical'
witness=on

# 主节点的repmgr.conf
node_id=1
node_name='primary'
conninfo='host=primary_ip port=52321 user=repmgr dbname=repmgr connect_timeout=2'
failover='automatic'
promote_command='/opt/kingbase/bin/repmgr standby promote -f /etc/repmgr.conf --log-to-file'
follow_command='/opt/kingbase/bin/repmgr standby follow -f /etc/repmgr.conf --log-to-file --upstream-node-id=%n'
monitor_interval_secs=2
connection_check_type='ping'
reconnect_attempts=3
reconnect_interval=5
```

### 2.3 etcd 仲裁配置（Patroni方案）

```yaml
# patroni.yml
scope: 'kingbase-cluster'
name: 'node1'

restapi:
  listen: '0.0.0.0:8008'
  connect_address: '10.0.0.1:8008'

etcd:
  hosts: '10.0.0.10:2379,10.0.0.11:2379,10.0.0.12:2379'

kingbase:
  data_dir: '/data/kingbase/data'
  bin_dir: '/opt/kingbase/Server/bin'
  config_dir: '/data/kingbase/data'
  listen_addresses: '*'
  port: 54321
  use_unix_socket: true

  authentication:
    superuser:
      username: 'system'
      password: 'SuperSecret'
    replication:
      username: 'replica'
      password: 'ReplicaSecret'

  parameters:
    wal_level: 'replica'
    hot_standby: 'on'
    max_wal_senders: 10
    max_replication_slots: 10
    wal_keep_size: '1GB'

tags:
  nofailover: false
  clonefrom: false
  noloadbalance: false
  replicatefrom: false
```

## 三、防脑裂 Fencing 机制

### 3.1 repmgr 防护

```ini
# repmgr.conf 关键防脑裂配置

# 故障检测超时（秒）
monitor_interval_secs=2

# 连接检查方式
connection_check_type='ping'  # 或 'connection'

# 重连尝试次数
reconnect_attempts=3
reconnect_interval=5

# 故障转移前检查
failover_validation_command='/usr/local/bin/validate_failover.sh %n'

# 故障转移后执行脚本（fencing）
failover_script='/usr/local/bin/failover_fence.sh %n %p'

# 故障转移超时
failover_timeout=30
```

### 3.2 Patroni DCS 防护

```yaml
# patroni.yml 关键配置

# DCS租约超时（秒），超时后leader key失效
# 这是最核心的脑裂防护机制
ttl: 30
# 循环间隔（秒）
loop_wait: 10
# 刷新leader key的超时
retry_timeout: 20

# 最大延迟（字节），超过则不参与故障转移
maximum_lag_on_failover: 1048576  # 1MB

# 最大延迟（字节），超过则不参与leader选举
maximum_lag_on_stop: 1048576

# 同步模式
synchronous_mode: false  # true则要求同步备库确认
synchronous_mode_strict: false
```

### 3.3 应用层 Fencing

```bash
#!/bin/bash
# failover_fence.sh - 故障转移后对旧主库执行fencing
# 参数: $1=新主节点ID, $2=旧主节点ID

NEW_PRIMARY=$1
OLD_PRIMARY=$2

# 1. 通过防火墙规则隔离旧主库
ssh admin@node${OLD_PRIMARY} "iptables -A INPUT -p tcp --dport 54321 -j DROP"

# 2. 停止旧主库的Kingbase服务
ssh kingbase@node${OLD_PRIMARY} "sys_ctl -D /data/kingbase/data stop -m fast"

# 3. 通知运维
echo "旧主库 node${OLD_PRIMARY} 已被fencing，新主库为 node${NEW_PRIMARY}" | \
  mail -s "Kingbase Failover Fencing" ops@company.com
```

## 四、脑裂检测

### 4.1 多PRIMARY检测

```sql
-- 检测1：确认当前节点是否为PRIMARY
SELECT sys_is_in_recovery();
-- false = PRIMARY, true = STANDBY

-- 检测2：检查是否有多个PRIMARY（需在所有节点执行）
-- 如果多个节点返回false，即为脑裂
SELECT @@SERVERNAME AS node_name,
       sys_is_in_recovery() AS is_in_recovery,
       inet_server_addr() AS server_ip,
       inet_server_port() AS server_port;

-- 检测3：检查复制连接
-- 在PRIMARY节点应看到备库连接
SELECT application_name,
       client_addr,
       state,
       sync_state
FROM sys_stat_replication;
-- 如果PRIMARY看不到备库连接，可能存在分区

-- 检测4：检查WAL一致性
-- 在所有节点执行，比较LSN
SELECT sys_current_wal_lsn();
-- PRIMARY的LSN应大于等于STANDBY
```

### 4.2 repmgr 集群检测

```bash
# 查看集群拓扑状态
repmgr cluster show

# 检查是否有脑裂标志（多个PRIMARY）
repmgr cluster show | grep primary | wc -l
# 正常应只有1个primary

# 查看集群事件
repmgr cluster event --limit=50

# 检查repmgr元数据
# 在repmgr数据库中
psql -d repmgr -c "SELECT node_id, node_name, active, type, upstream_node_name FROM repmgr.nodes;"
```

### 4.3 Patroni 集群检测

```bash
# 查看集群状态
patronictl list

# 检查DCS中的leader信息
etcdctl get /service/kingbase-cluster/leader
etcdctl get /service/kingbase-cluster/sync
etcdctl get /service/kingbase-cluster/initialize

# 查看集群历史
patronictl history
```

## 五、脑裂处置决策树

```
检测到脑裂（多个PRIMARY）
    │
    ├── 场景A: 网络分区导致
    │   ├── 有quorum的一方保留PRIMARY
    │   ├── 无quorum的一方应自动降级（Patroni DCS过期）
    │   └── 如未自动降级：手动fencing + 停止孤立PRIMARY
    │
    ├── 场景B: 强制promote后脑裂
    │   ├── 原PRIMARY仍在线
    │   ├── 新PRIMARY已接管服务
    │   └── 处置：fencing原PRIMARY，sys_rewind后重新加入
    │
    └── 场景C: Witness/DCS故障
        ├── 仲裁恢复 → 正常运行
        └── 仲裁无法恢复 → 人工干预，选择数据最新的节点
```

### 脑裂恢复步骤

```bash
# 步骤1：确认唯一主库
# 在所有节点执行
su - kingbase
psql -c "SELECT sys_is_in_recovery(), sys_current_wal_lsn();"

# 步骤2：隔离脑裂节点（在孤立PRIMARY上执行）
# 停止服务
sys_ctl -D /data/kingbase/data stop -m fast

# 步骤3：使用sys_rewind修复数据发散
sys_rewind -D /data/kingbase/data \
  --source-server="host=legitimate_primary_ip port=54321 user=replica dbname=postgres"

# 步骤4：配置recovery并启动
echo "primary_conninfo='host=legitimate_primary_ip port=52321'" >> \
  /data/kingbase/data/kingbase.auto.conf
touch /data/kingbase/data/recovery.signal

sys_ctl -D /data/kingbase/data start

# 步骤5：验证同步恢复
# 在合法主库执行
psql -c "SELECT application_name, state FROM sys_stat_replication;"
```

## 六、最佳实践建议

1. **仲裁配置**：优先使用etcd三节点集群作为DCS，避免单点故障
2. **TTL与loop_wait**：TTL设置为loop_wait的3-5倍，避免误判
3. **maximum_lag_on_failover**：设置合理阈值，避免数据丢失过多的节点成为主库
4. **fencing脚本**：配置failover后自动fencing旧主库
5. **监控告警**：配置多PRIMARY检测告警，实现秒级响应
6. **定期演练**：定期进行脑裂场景演练，验证防护机制有效性
7. **同步模式**：核心系统启用synchronous_mode确保RPO=0
8. **WAL保留**：配置wal_keep_size确保备库恢复时有足够WAL
