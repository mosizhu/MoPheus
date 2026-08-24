---
name: "db-mysql-ha-switch-plan"
description: "用于生成 MySQL 主库切换预案，覆盖计划内 switchover 与故障 failover 两种场景，产出仲裁判定、脑裂风险判定、提升新主（提升候选从库为主）、应用连接切换（VIP/ProxySQL/Router）的步骤序列与回退方案。适用场景：当用户需要规划主库切换、确认切换仲裁与脑裂判定、生成提升新主与应用连接切换步骤时触发。禁用场景：本技能为预案/命令生成，严禁实际执行主库切换、不修改集群状态、不操作 VIP/路由/连接池、不提升真实节点，仅产出切换预案与命令步骤，不调用其他 Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "primary_host"
    type: "string"
    required: true
    default: ""
    desc: "当前主库地址（host:port）"
  - name: "candidate_host"
    type: "string"
    required: true
    default: ""
    desc: "候选新主地址（host:port，通常为数据最新的从库）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 主库切换预案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出主库切换的预案与命令步骤，不直接执行。

## 核心能力
- 生成主库切换预案：switchover（计划内）/ failover（故障）流程、仲裁与脑裂判定、提升候选从库为新主、应用连接切换（VIP/ProxySQL/MySQL Router）步骤及回退方案。

## 适用场景
- 规划主库计划内切换（维护、升级、迁移）。
- 主库故障后的 failover 切换预案设计。
- 确认切换仲裁、脑裂判定与应用连接切换步骤。

## 禁用场景 / 安全边界
- 不实际执行主库切换、不提升真实节点、不修改集群状态。
- 不操作 VIP/路由/连接池、不重启应用。
- 不调用其他 Skill，仅按需手动触发，仅产出预案与命令。

## 执行逻辑（预案生成步骤）
1. 读取 primary_host / candidate_host，确认切换类型（switchover/failover）。
2. 生成前置检查清单（候选从库复制已追平、无数据丢失、只读关闭预期）。
3. 生成仲裁与脑裂判定逻辑（在线成员多数派、原主是否存活、避免双主）。
4. 生成切换步骤：原主只读/隔离 → 候选从库追平并提升主 → 应用连接切换 → 旧主重建为从。
5. 生成回退方案（如提升失败、应用无法切换时的回退路径）。
6. 输出结构化切换预案。

## 预案模板输出（命令仅生成，不执行）

### 切换前检查（候选从库）
```sql
SHOW REPLICA STATUS\G           -- 确认 Replica_SQL_Running=Yes 且 Seconds_Behind_Source≈0
SELECT @@global.read_only;      -- 预期 ON（候选从库）
SELECT @@global.gtid_executed;  -- 与原主对比，确认已追平
```

### 仲裁与脑裂判定
```
判定逻辑：
1) 在线成员是否满足多数派（节点数/2+1）？
2) 原主是否仍存活并可写入？（failover 时必须先隔离原主，避免双写）
3) 候选从库是否为数据最新副本（GTID 最大）？
任一不满足则中止切换，进入人工评审。
```

### 提升新主（候选从库）
```sql
-- 1) 确保复制追平后停止复制
STOP REPLICA;
-- 2) 关闭只读，提升为可读写主库
SET GLOBAL read_only = OFF;
SET GLOBAL super_read_only = OFF;
-- （MGR 场景由组内自动选举；Orchestrator/MHA 由工具执行提升）
```

### 应用连接切换
```
- VIP 方案：将 VIP 从原主漂移到新主（由运维/网络执行）
- ProxySQL 方案：更新后端主库地址（UPDATE mysql_servers / 调度器重配置）
- MySQL Router 方案：Router 自动路由（依赖 MGR 元数据，无需手工）
```

### 旧主重建为从（回退/恢复路径）
```sql
-- 旧主恢复后，作为从库重新挂载到新主
CHANGE REPLICATION SOURCE TO SOURCE_HOST='<new_primary>', SOURCE_AUTO_POSITION=1;
START REPLICA;
```

## 异常处理
- 候选从库未追平（Seconds_Behind_Source 大）：提示先等待追平或评估数据丢失，不生成"强制提升"命令。
- primary_host/candidate_host 缺失：提示补全，不生成预案。

## 输出格式
结构化切换预案文档，包含：切换类型、前置检查清单、仲裁/脑裂判定、提升步骤、应用连接切换、回退方案。
