---
name: "db-kingbase-split-brain-guard"
description: "Kingbase主备集群脑裂(split-brain)检测与防护技能。核心能力：检测是否存在多个primary、repmgr witness/etcd/raft仲裁节点状态、网络分区防护机制(fencing)、安全确认唯一主库(timeline/LSN比较)，输出脑裂风险判定与人工处置建议。适用场景：网络抖动后集群状态核验、多主冲突排查、切换后唯一主库确认。禁用场景：不自动执行failover/promote、不修改集群配置、不重启节点。"
version: "v1.0.0"
tags:
  - "db-query"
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
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

> 负责 Kingbase 脑裂检测与防护：仅检测与给出人工处置建议、不自动执行 failover/promote、不修改集群配置、不重启节点。

## 一、推理框架：脑裂检测与防护链

以「只检测、不处置」为原则，沿以下链路逐级推理。任何一步出现可疑信号都应继续向下取证，最终只在结论中给出风险等级与人工处置建议，绝不自动切换。

```
[开始] 获取各节点连接信息(instance_host / instance_port)
   │
   ▼
[步骤1] 检测多 primary
   │        ├─ repmgr cluster show / repmgr.show_nodes()
   │        └─ 是否出现 ≥2 个 primary？ ──是──▶ 标记「多主冲突/疑似脑裂」
   ▼
[步骤2] 仲裁节点状态核验
   │        ├─ repmgr witness show / etcd / raft 健康状态
   │        └─ 仲裁是否可用？能否据此判定唯一主库？
   ▼
[步骤3] 网络分区防护(fencing)核查
   │        ├─ 故障/失联节点是否已被隔离(fencing)
   │        └─ 是否存在双写可达的分裂网络域？
   ▼
[步骤4] 唯一主库确认(timeline / LSN 比较)
   │        ├─ 取各候选主库 timeline 与 flush/redo LSN
   │        └─ 比较 timeline 是否单调、LSN 是否分叉(fork)
   ▼
[步骤5] 风险判定与人工处置建议
   │        └─ 输出风险等级 + 人工确认清单(不自动切换)
   ▼
[结束] 仅给出检测结论与建议，交人工确认后处置
```

## 二、诊断步骤

> 以下所有命令均为只读/查询性质。执行前请确认已拿到集群每个节点的连接信息（host/port/可连接账号），以便逐一排查，避免只看单点视角误判。

**步骤 1：收集并确认各节点连接信息**
- 从请求参数 `instance_host`、`instance_port`（默认 54321）出发，列出集群全部节点的可达地址。
- 逐一建立只读连接（ksql），确保后续命令对每个节点都执行，而非仅主库。

**步骤 2：检测是否存在多个 primary（多主冲突）**

在每个节点上分别执行 repmgr 只读状态命令：

```bash
repmgr cluster show
repmgr node check
```

同时从 repmgr 内置视图读取节点角色（只读查询）：

```sql
SELECT node_id, node_name, type, upstream_node_id, active, priority
  FROM repmgr.show_nodes();
```

判定要点：若 `repmgr cluster show` 或 `repmgr.show_nodes()` 的输出中 `type` 为 `primary` 的记录出现 ≥2 条，且各自均可写，则存在「多主冲突」，是脑裂的直接信号。

**步骤 3：核验仲裁节点状态（witness / etcd / raft）**

repmgr witness 节点状态（只读）：

```bash
repmgr witness show
```

若集群采用 etcd/raft 作为外部仲裁，读取其健康状态（只读）：

```bash
etcdctl endpoint status --write-out=table
etcdctl endpoint health --write-out=table
```

判定要点：仲裁节点是否健康、是否能对「唯一主库」形成多数派共识；若仲裁自身不可用，则自动选主/确认机制失效，需人工介入。

**步骤 4：网络分区防护（fencing）核查**

通过复制状态视图确认各备库是否仍能接收主库 WAL（只读）：

```sql
SELECT application_name, state, sync_state,
       sent_lsn, write_lsn, flush_lsn, replay_lsn
  FROM sys_stat_replication;
```

判定要点：失联节点是否仍存在「可达且可写」的分裂网络域；若存在，则说明 fencing 未完全隔离，脑裂风险高。

**步骤 5：安全确认唯一主库（timeline / LSN 比较）**

在各候选主库上分别读取控制文件检查点与复制进度（只读）：

```sql
SELECT timeline_id, checkpoint_lsn, redo_lsn
  FROM sys_control_checkpoint();

SELECT node_id, node_name, type, timeline, active
  FROM repmgr.nodes;
```

判定要点：
- **timeline**：主库故障切换后会推进 timeline；若两节点 timeline 不一致，旧 timeline 一侧应被视为历史分支。
- **LSN**：比较各候选主库的 `flush_lsn`/`checkpoint_lsn`，确认是否存在单调领先的「权威主库」或已发生 LSN 分叉（fork，两侧互不包含）。

## 三、输出解读

### 如何判定脑裂风险

| 信号 | 表现 | 风险等级 |
| --- | --- | --- |
| 多 primary | `repmgr cluster show`/`repmgr.show_nodes()` 出现 ≥2 个 `primary` 且均可写 | 高（疑似脑裂） |
| timeline 不一致 | 多节点 `sys_control_checkpoint()` 的 `timeline_id` 不同步 | 高 |
| LSN 分叉 | 候选主库 LSN 互不包含，无法相互追平 | 高 |
| 仲裁不可用 | `repmgr witness show` 异常或 etcd/raft 多数派丢失 | 中-高 |
| fencing 未隔离 | 失联节点仍可达可写（分裂网络域存在） | 高 |
| 仅单 primary 且 LSN 单调 | 集群状态一致、复制正常 | 低（无脑裂） |

### 人工处置建议框架（必须由人工确认后再处置）

1. **先取证据、后下结论**：完整保存上述各节点的 `repmgr cluster show`、`sys_stat_replication`、`sys_control_checkpoint()` 输出，作为研判依据。
2. **人工确认唯一主库**：依据 timeline 单调性与 LSN 包含关系，由人工判定哪一侧为「权威主库」，哪一侧为需要降级的「分裂分支」。
3. **隔离而非切换**：在人工确认前，优先通过外部手段（如网络隔离、下电）fencing 可疑节点，避免双写扩大数据分歧。
4. **降级/重建分歧节点**：对于被判定为分支的旧节点，由人工决定以 standby 身份重新加入（重做或重 clone），恢复单主结构。
5. **复盘与演练**：记录 RTO/RPO 影响，补充自动化 fencing 与仲裁健康监控，降低再次脑裂概率。

> 重要：本技能只产出检测结论与处置建议清单，**绝不自动执行切换、提升、重加入等改动操作**；任何实际变更必须由具备权限的人员在确认后手动执行。

## 四、安全边界

- **安全等级 `safe_level: query`**：本技能仅执行只读查询与只读状态查看，不发起任何写操作、配置变更或进程控制。
- **仅检测与建议**：输出脑裂风险判定与人工处置建议，所有实际处置动作交由人工在确认后执行。
- **禁用场景（一律不执行）**：
  - 不自动执行 failover / promote 等角色切换；
  - 不修改集群配置（含 repmgr.conf、kingbase.conf 等）；
  - 不重启 / 关闭数据库或操作系统实例；
  - 不 kill 或终止任何数据库 / 操作系统进程；
  - 不执行任何 repmgr 改状态命令（如 standby switchover / failover / promote / node rejoin）；
  - 不执行任何写库、删库、删表、清表、赋权、改角色、修改系统参数等写操作。

- **仅允许命令范围**：只读 SQL（`SELECT` 类查询、`sys_stat_replication`、`sys_control_checkpoint()`、`repmgr.nodes` 等视图/函数）与 repmgr 只读状态命令（`repmgr cluster show` / `repmgr node check` / `repmgr standby show` / `repmgr witness show`）。
