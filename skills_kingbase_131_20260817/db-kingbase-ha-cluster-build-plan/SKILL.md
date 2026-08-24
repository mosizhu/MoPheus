---
name: "db-kingbase-ha-cluster-build-plan"
description: "Kingbase高可用集群搭建方案生成技能。核心能力：生成Patroni/repmgr集群搭建方案，包含etcd部署、Patroni配置、流复制初始化、VIP管理、应用连接方案。适用场景：新建Patroni/repmgr高可用集群、扩容备节点。禁用场景：不实际部署集群，仅产出配置方案与步骤。"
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

# Kingbase 高可用集群搭建方案

## 1. 技能概述

本技能用于生成Kingbase高可用集群搭建方案，覆盖Patroni和repmgr两种主流HA方案。

## 2. 方案选型对比

| 维度 | Patroni | repmgr |
|------|---------|--------|
| 自动故障转移 | 原生支持 | 需配合repmgrd |
| 仲裁机制 | etcd/Consul/ZooKeeper | witness server |
| 配置管理 | 动态配置 | 静态配置 |
| VIP管理 | 集成callback脚本 | 需外部脚本 |
| 适用场景 | 生产环境推荐 | 中小规模环境 |

## 3. Patroni集群方案

### 3.1 架构设计
```
                    ┌─────────────┐
                    │   etcd集群   │
                    │ (3节点仲裁)  │
                    └──────┬──────┘
                           │
          ┌────────────────┼────────────────┐
          │                │                │
    ┌─────┴─────┐   ┌─────┴─────┐   ┌─────┴─────┐
    │  Kingbase  │   │  Kingbase  │   │  Kingbase  │
    │  Primary   │←──│  Standby1  │←──│  Standby2  │
    │ + Patroni  │   │ + Patroni  │   │ + Patroni  │
    └─────┬─────┘   └───────────┘   └───────────┘
          │
    ┌─────┴─────┐
    │   VIP     │
    │ (haproxy) │
    └───────────┘
```

### 3.2 etcd部署配置
```yaml
# /etc/etcd/etcd.yml (节点1)
name: 'etcd1'
data-dir: '/var/lib/etcd'
listen-peer-urls: 'http://192.168.1.10:2380'
listen-client-urls: 'http://192.168.1.10:2379,http://127.0.0.1:2379'
initial-cluster: 'etcd1=http://192.168.1.10:2380,etcd2=http://192.168.1.11:2380,etcd3=http://192.168.1.12:2380'
initial-cluster-state: 'new'
initial-cluster-token: 'kingbase-ha-cluster'
```

### 3.3 Patroni配置
```yaml
# /etc/patroni/patroni.yml (Primary节点)
scope: kingbase_ha
name: node1

restapi:
  listen: 192.168.1.10:8008
  connect_address: 192.168.1.10:8008

etcd:
  hosts: 192.168.1.10:2379,192.168.1.11:2379,192.168.1.12:2379

kingbase:
  listen: 0.0.0.0:54321
  connect_address: 192.168.1.10:54321
  data_dir: /data/kingbase/data
  bin_dir: /opt/kingbase/Server/bin
  config_dir: /data/kingbase/data
  pgpass: /tmp/.pgpass
  authentication:
    superuser:
      username: system
      password: <encrypted_password>
    replication:
      username: replicator
      password: <encrypted_password>
  parameters:
    wal_level: replica
    hot_standby: 'on'
    max_wal_senders: 10
    max_replication_slots: 10
    wal_keep_size: 1024MB
    archive_mode: 'on'
    archive_command: 'cp %p /archive/%f'

tags:
    nofailover: false
    noloadbalance: false
    clonefrom: false
    nosync: false
```

### 3.4 VIP管理脚本
```bash
#!/bin/bash
# /etc/patroni/vip.sh
VIP="192.168.1.100"
DEV="eth0"

case "$1" in
  leader|master)
    ip addr add $VIP/32 dev $DEV
    arping -A -c 3 -I $DEV $VIP
    ;;
  follower|standby)
    ip addr del $VIP/32 dev $DEV 2>/dev/null
    ;;
esac
```

## 4. repmgr集群方案

### 4.1 repmgr配置
```ini
# /etc/repmgr.conf (Primary节点)
node_id=1
node_name='node1'
conninfo='host=192.168.1.10 user=repmgr dbname=repmgr connect_timeout=2'
data_directory='/data/kingbase/data'
replication_type=physical
repmgrd_service='repmgrd'
failover=automatic
promote_command='/usr/bin/repmgr standby promote'
follow_command='/usr/bin/repmgr standby follow --upstream-node-id=%n'
priority=100
connection_check_type=ping
reconnect_attempts=3
reconnect_interval=5
monitoring_history=yes
monitor_interval_secs=2
```

## 5. 部署步骤序列

1. **环境准备**: 安装Kingbase、Patroni/repmgr、etcd
2. **etcd集群初始化**: 3节点etcd集群启动
3. **Primary节点配置**: 初始化主库，创建复制用户
4. **Patroni/repmgr配置**: 编写配置文件
5. **备库克隆**: 使用sys_basebackup初始化备库
6. **启动Patroni/repmgr**: 启动HA服务
7. **VIP配置**: 配置虚拟IP和回调脚本
8. **应用连接配置**: 配置连接池（PgBouncer）
9. **故障转移测试**: 验证自动切换
10. **监控接入**: 接入Prometheus+Grafana

## 6. 应用连接方案

```ini
# PgBouncer配置
[databases]
kingbase = host=192.168.1.100 port=54321 dbname=appdb

[pgbouncer]
listen_addr = 0.0.0.0
listen_port = 6432
auth_type = md5
auth_file = /etc/pgbouncer/userlist.txt
pool_mode = transaction
max_client_conn = 200
default_pool_size = 20
```
