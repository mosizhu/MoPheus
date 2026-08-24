---
name: "db-mysql-dr-readiness-check"
description: "MySQL容灾就绪度评估技能。评估复制拓扑健康度、备份可用性、RTO/RPO达标度、切换就绪度，输出就绪度评分与缺口清单。禁用场景：不执行备份、不执行切换、不修改配置、仅只读评估、不调用其他Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "check_scope"
    type: "string"
    required: false
    default: "all"
    desc: "评估范围：all（全部）/topology（复制拓扑）/backup（备份可用）/rto_rpo（RTO/RPO）/switch（切换就绪）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---
# MySQL 容灾就绪度评估

## 核心能力

评估备份策略可用性、复制拓扑健康度、Binlog连续性、RTO/RPO达标度、容灾演练准备度与切换预案就绪度，输出就绪度评分与缺口清单。

## 适用场景

- 容灾建设验收
- 演练前自查
- 定期容灾巡检
- SLA达标验证

## 禁用场景

- 不执行备份、不执行切换
- 不修改配置
- 仅只读评估

## 评估维度与查询

### 1. 复制拓扑健康度（25分）

```sql
-- 主从复制状态
SELECT CHANNEL_NAME, SERVICE_STATE, LAST_ERROR_NUMBER, LAST_ERROR_MESSAGE,
       RECEIVED_TRANSACTION_SET, LAST_QUEUED_TRANSACTION
FROM performance_schema.replication_connection_status;

-- SQL线程状态
SELECT SERVICE_STATE, LAST_ERROR_NUMBER, REMAINING_DELAY
FROM performance_schema.replication_applier_status;

-- 复制延迟
SELECT 
  Seconds_Behind_Source
FROM (
  SELECT PRIMARY_SECONDS_BEHIND_SOURCE as Seconds_Behind_Source
  FROM performance_schema.replication_connection_status
) t;

-- GTID一致性
SELECT @@GLOBAL.gtid_executed as primary_gtid;
-- 在从库执行: SELECT @@GLOBAL.gtid_executed as replica_gtid;
```

### 2. 备份可用性（25分）

```sql
-- 检查Binlog保留
SHOW VARIABLES LIKE 'binlog_expire_logs_seconds';
SHOW BINARY LOGS;

-- 检查备份状态
-- 查看最近备份文件: ls -la /backup/
-- 检查备份完整性: xtrabackup --stats --target-dir=/backup/latest
```

### 3. RTO/RPO评估（25分）

```sql
-- RPO评估（复制延迟 = RPO）
-- Seconds_Behind_Source 接近0 → RPO≈0
-- Seconds_Behind_Source > 60 → RPO>60s

-- RTO评估
-- MGR自动切换: RTO ≈ 10-30s
-- MHA切换: RTO ≈ 30-120s
-- 手动切换: RTO ≈ 5-30min

-- Binlog频率 = RPO上限（异步复制）
SHOW VARIABLES LIKE 'sync_binlog';
SHOW VARIABLES LIKE 'binlog_flush_period';
```

### 4. 切换就绪度（25分）

```sql
-- MGR集群状态
SELECT MEMBER_ID, MEMBER_HOST, MEMBER_ROLE, MEMBER_STATE
FROM performance_schema.replication_group_members;

-- 检查候选主库
SELECT MEMBER_HOST, MEMBER_ROLE,
       GROUP_REPLICATION_MEMBER_WEIGHT as weight
FROM performance_schema.replication_group_members;

-- 半同步复制状态
SHOW VARIABLES LIKE 'rpl_semi_sync_source%';
SHOW STATUS LIKE 'Rpl_semi_sync_source_status';
```

## 就绪度评分标准

| 维度 | 满分 | 评分标准 |
|------|------|---------|
| 复制拓扑 | 25 | 主从正常=15, 无延迟=5, GTID一致=5 |
| 备份可用 | 25 | 全量备份=10, Binlog连续=10, PITR可行=5 |
| RTO/RPO | 25 | RPO<10s=10, RTO<60s=10, SLA达标=5 |
| 切换就绪 | 25 | 自动切换=10, 预案就绪=10, DNS/Proxy就绪=5 |

| 总分 | 等级 | 状态 |
|------|------|------|
| 90-100 | A | 容灾就绪 |
| 75-89 | B | 基本就绪，有改进空间 |
| 60-74 | C | 存在风险，需整改 |
| <60 | D | 容灾不达标，需紧急整改 |
