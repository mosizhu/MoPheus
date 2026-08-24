---
name: "db-kingbase-ha-topology-select"
description: "Kingbase高可用拓扑选型顾问技能。对比流复制/Patroni/repmgr/读写分离方案的RTO/RPO、复杂度与运维成本，输出选型建议与适用边界。禁用场景：本技能为只读顾问，不部署或切换任何HA组件；不执行故障转移与配置变更；仅产出选型决策与对比分析"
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

# Kingbase 高可用拓扑选型顾问

## 核心能力

针对高可用需求场景，对比流复制+Keepalived、Patroni+etcd、repmgr+Keepalived三种方案的RTO/RPO、一致性保证与运维成本，输出选型建议与适用边界。

## 适用场景

- 规划高可用架构、在流复制/Patroni/repmgr间做技术选型决策
- 评估现有HA方案合理性
- 高可用架构演进规划

## 禁用场景

- 本技能为只读顾问，不部署或切换任何HA组件
- 不执行故障转移与配置变更
- 仅产出选型决策与对比分析

## 方案对比

| 维度 | 流复制+Keepalived | Patroni+etcd | repmgr+Keepalived |
|------|------------------|-------------|-------------------|
| RTO | 30-120秒 | 10-30秒 | 30-60秒 |
| RPO | 异步:秒级/同步:0 | 可配置:0-秒级 | 异步:秒级/同步:0 |
| 自动故障转移 | 需脚本 | 原生支持 | 支持 |
| 一致性保证 | 同步复制 | 同步+Quorum | 同步复制 |
| 运维复杂度 | 中 | 高 | 中低 |
| 部署难度 | 中 | 高 | 低 |
| 社区活跃度 | - | 高 | 中 |
| Kingbase兼容 | 原生 | 兼容 | 兼容 |

## 决策树

```
数据量<500GB且QPS<5000？
├── 是
│   ├── 需要自动故障转移？
│   │   ├── 是 → Patroni+etcd（推荐，RTO最优）
│   │   └── 否 → 流复制+Keepalived（简单可靠）
│   └── 预算有限？
│       └── 是 → repmgr+Keepalived（低成本）
└── 否
    ├── 需要读写分离？
    │   ├── 是 → Patroni+etcd+读写分离中间件
    │   └── 否 → 流复制+Keepalived（同步模式）
    └── 跨机房容灾？
        └── 是 → Patroni+etcd跨机房部署
```

## 选型评估查询

```sql
-- 评估当前实例规模
SELECT sys_size_pretty(sys_database_size(current_database())) as db_size;

-- 评估连接数
SHOW max_connections;
SELECT count(*) FROM sys_stat_activity;

-- 评估WAL生成速率
SELECT * FROM sys_stat_wal;

-- 检查当前复制配置
SELECT * FROM sys_stat_replication;
SHOW wal_level;
SHOW max_wal_senders;
SHOW synchronous_commit;
SHOW synchronous_standby_names;
```

## 输出格式

选型报告应包含：需求分析、方案对比矩阵、推荐方案及理由、部署架构图描述、RTO/RPO评估、运维成本分析。
