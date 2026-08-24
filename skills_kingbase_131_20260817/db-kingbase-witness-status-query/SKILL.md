---
name: db-kingbase-witness-status-query
description: "Kingbase repmgr 仲裁（witness）节点状态查询技能。核心能力：通过 repmgr witness show 与 repmgr.nodes 核查 witness 节点存在性、健康度、位置（location）与对选主仲裁的支撑；评估 witness 不可用时的脑裂风险。适用场景：witness 节点健康检查、仲裁失效排查、自动故障转移前仲裁就绪确认。禁用场景：不部署/移除 witness、不执行 failover/promote、不修改 repmgr.conf、不重启节点。"
version: v1.0.0
tags:
  - "db-query"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
support_db: kingbase
safe_level: query
author: "出厂预置"
update_time: 2026-08-17
---

> 负责 Kingbase repmgr 仲裁（witness）节点状态查询：仅查询、不部署/移除 witness、不修改配置、不重启实例、不执行 failover/promote。

## 〇、Kingbase 配置与命名说明

> ⚠️ **命名差异**：配置文件 `kingbase.conf` / `repmgr.conf`，工具 `ksql` / `repmgr`，视图 `sys_` 前缀。witness 机制与 PostgreSQL repmgr 一致，但 Kingbase 读写分离集群还支持 **etcd/raft 外部仲裁**路径，需两条线都核查。

| 用途 | Kingbase | PostgreSQL |
|-----|---------|-----------|
| 仲裁节点状态 | `repmgr witness show` | 同 |
| 节点元数据 | `repmgr.nodes` | 同 |
| 复制发送视图 | `sys_stat_replication` | `pg_stat_replication` |
| 外部仲裁健康 | `etcdctl endpoint health` | 同 |

---

## 一、推理框架：witness 仲裁状态核查链

```
[开始] 获取集群连接(instance_host / port / db_name)
   │
   ▼
[步骤1] witness 是否存在
   │       repmgr.nodes WHERE type='witness'
   │       └─ 无 witness → 自动 failover 依赖外部仲裁(etcd/raft)
   ▼
[步骤2] witness 健康(witness 节点上)
   │       repmgr witness show
   │       └─ status / location / voting / last_seen
   ▼
[步骤3] 主库视角仲裁支撑
   │       repmgr cluster show: witness 列为健康
   │       sys_stat_replication: 是否含 witness 连接(仅部分模式)
   ▼
[步骤4] 外部仲裁健康(若用 etcd/raft)
   │       etcdctl endpoint health / status
   ▼
[步骤5] 风险判定
   │       witness 不可用 / 同故障域 → 脑裂风险升高
   ▼
[结束] 输出仲裁状态与脑裂风险(不处置)
```

---

## 二、诊断步骤（全部只读）

### 步骤 1：witness 是否存在

```sql
-- 集群中是否有 witness 节点（只读）
SELECT node_id, node_name, type, location, active, priority
FROM repmgr.nodes
WHERE type = 'witness';

-- 友好视图
SELECT * FROM repmgr.show_nodes WHERE type = 'witness';
```

### 步骤 2：witness 健康（在 witness 节点执行）

```bash
repmgr witness show
```

关注输出中的 `status`（应为 running）、`location`（应与 primary/standby 不同故障域）、`Node ID`、最近心跳。

### 步骤 3：主库视角仲裁支撑

```bash
# 主库上确认 witness 在集群中健康
repmgr cluster show
```

```sql
-- 主库发送侧是否包含 witness 连接（取决于 repmgr 配置）
SELECT application_name, state, sync_state
FROM sys_stat_replication
WHERE application_name LIKE '%witness%';
```

### 步骤 4：外部仲裁健康（etcd/raft 路径）

```bash
# 若集群采用 etcd 作为外部仲裁（读写分离集群常见）
etcdctl endpoint health --write-out=table
etcdctl endpoint status --write-out=table
```

> 若集群**无 witness 且依赖 etcd/raft**，则步骤 1~3 可能无 witness 记录，此时以步骤 4 的 etcd/raft 健康作为仲裁就绪判定依据。

### 步骤 5：风险判定表

| 信号 | 表现 | 风险 |
|------|------|------|
| 无 witness 且无外部仲裁 | 自动 failover 无 tie-breaker | 高（脑裂） |
| witness 失联 | `repmgr witness show` 异常 / last_seen 陈旧 | 高 |
| witness 同故障域 | location 与 primary 相同 | 中（共毁） |
| 外部仲裁多数派丢失 | etcd/raft endpoint health 失败 ≥ 半数 | 高 |
| witness 健康且跨域 | status=running，location 独立 | 低 |

---

## 三、Kingbase 与 PostgreSQL 差异要点

1. **witness 机制一致**：`repmgr witness` 命令与 PG repmgr 完全相同，作用是提供第三票打破平局、防止双主脑裂。
2. **双仲裁路径**：Kingbase 读写分离集群除 repmgr witness 外，常采用 **etcd / raft** 作为外部仲裁以实现更稳健的自动选主——这是 Kingbase 相对社区 PG repmgr 的常见增强，核查时需两条线兼顾。
3. **部署位置要求**：witness 必须置于独立故障域（不同主机/机架/可用区），与生产 primary/standby 隔离，否则丧失仲裁意义。
4. **视图前缀**：涉及复制状态一律用 `sys_` 前缀（`sys_stat_replication`）。

---

## 四、能力边界与关联技能

- **与 split-brain-guard 的边界**：split-brain-guard 在脑裂检测中"会"顺带查 witness，但本技能是 witness 的**专项健康检查**（存在性/健康/位置/外部仲裁），更细致；发现风险时二者互补，实际脑裂处置转交 split-brain-guard。
- **与 repmgr-status-detail 的边界**：节点角色总览见 repmgr-status-detail；本技能聚焦仲裁节点这一特定角色。
- **禁用**：不部署/移除 witness、不执行 failover/promote、不修改 repmgr.conf、不重启节点。

---

## 五、异常处理

- 单实例/无 repmgr：提示非 repmgr 集群，无 witness 概念。
- 无 witness 记录：提示检查是否采用 etcd/raft 外部仲裁，转步骤 4。
- etcdctl 不可用：标记外部仲裁状态 unknown，建议人工确认。
- 本技能为 `safe_level: query`，仅查询与只读状态命令。

---

## 六、安全边界（汇总）

- 仅允许：只读 SQL（repmgr.nodes / repmgr.show_nodes / sys_stat_replication 等）、repmgr 只读命令（`repmgr witness show` / `repmgr cluster show` / `repmgr node check`）、etcdctl 只读健康查询。
- 禁用：部署/移除 witness、执行 failover/promote、修改 repmgr.conf/kingbase.conf、重启实例、kill 进程、任何写操作。
