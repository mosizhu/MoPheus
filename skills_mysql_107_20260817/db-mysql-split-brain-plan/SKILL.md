---
name: "db-mysql-split-brain-plan"
description: "用于生成 MySQL 高可用集群脑裂防护方案，产出 quorum（多数派）判定、witness（仲裁节点）设计、STONITH/ fencing（隔离）决策与防护步骤。适用场景：当用户需要规划高可用集群脑裂防护、设计仲裁与隔离机制、生成 fencing/STONITH 决策步骤时触发。禁用场景：本技能为方案/命令生成，严禁实际执行隔离/fencing/STONITH、不重启实例、不操作网络与电源设备，仅产出防护方案与决策步骤，不调用其他 Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "cluster_topology"
    type: "string"
    required: true
    default: ""
    desc: "集群拓扑描述，含节点列表与角色（如 3节点MGR单主 / 1主2从+VIP+ProxySQL / Orchestrator 3节点）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 脑裂防护方案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出脑裂防护的方案与决策步骤，不直接执行。

## 核心能力
- 生成脑裂防护方案：多数派（quorum）判定规则、witness 仲裁节点设计、STONITH/fencing 隔离决策与防护步骤，附各高可用架构的防脑裂要点。

## 适用场景
- 规划高可用集群脑裂防护机制。
- 设计 quorum/witness 仲裁与选举规则。
- 生成 STONITH/fencing 隔离决策步骤（故障隔离防双写）。

## 禁用场景 / 安全边界
- 不实际执行隔离、fencing、STONITH、不重启实例。
- 不操作网络设备、电源设备、存储锁。
- 不调用其他 Skill，仅按需手动触发，仅产出方案与决策步骤。

## 执行逻辑（方案生成步骤）
1. 读取 cluster_topology，识别架构类型（MGR / 主从+VIP / Orchestrator / MHA）。
2. 生成多数派判定规则（节点数应为奇数，在线≥半数+1 才允许选主/写入）。
3. 生成 witness/仲裁设计（外部仲裁节点或第三方锁服务防双主）。
4. 按架构生成 fencing 决策：网络隔离时如何"杀掉"失联方、如何避免双写。
5. 输出结构化脑裂防护方案与决策树。

## 方案模板输出（步骤仅生成，不执行）

### 多数派（quorum）原则
```
- 集群节点数建议为奇数（3/5），确保可形成唯一多数派。
- 只有获得 ≥ (N/2 + 1) 在线成员认可的节点才能成为可写主库。
- 失去多数派的少数派分区必须自动降级为只读/拒绝写入。
```

### 各架构防护要点
```
MGR：依赖组内 Paxos 多数派，少数派分区自动不可写；无需外部 fencing，但需保证网络分区后能自动恢复。
主从+Keepalived/VIP：必须引入 fencing（如通过仲裁脚本探测原主存活，失联即 shutdown/封禁 VIP），避免 VIP 双漂。
Orchestrator：启用 -- raft 仲裁 + 防脑裂的 Promotion 规则；配合设置 Prevent'split-brain'。
MHA：依赖 manager 单点仲裁；需配合 fencing 脚本防止旧主恢复后双写。
```

### fencing / STONITH 决策（故障隔离）
```
决策树：
1) 主库失联但网络分区？→ 由 witness 判定哪侧为多数派。
2) 少数派侧（含疑似原主）是否仍在写入？→ 立即 fencing：
   - 软隔离：通过代理/路由层摘除其写入入口。
   - 硬隔离（STONITH）：断电/关机/存储锁（由运维平台执行，本技能仅描述步骤）。
3) 确认唯一可写主库后，才允许应用连接切换。
```

## 异常处理
- cluster_topology 缺失或描述不清：提示补充节点数与架构类型，无法生成针对性方案。
- 双活/多写架构（如多主 MGR）：明确标注"多写架构不防脑裂，需业务层幂等与冲突处理"，不强行套用单主 fencing。

## 输出格式
结构化脑裂防护方案文档，包含：多数派规则、witness 设计、各架构防护要点、fencing/STONITH 决策树、风险提示。
