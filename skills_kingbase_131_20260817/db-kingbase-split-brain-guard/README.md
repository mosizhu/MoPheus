# Kingbase 脑裂防护检测

## 能力简介

`db-kingbase-split-brain-guard` 是一个面向 KingbaseES 主备集群的**只读脑裂（split-brain）检测与防护技能**。它通过对各节点执行只读查询与 repmgr 只读状态命令，检测集群是否存在多个可写主库、仲裁节点是否健康、网络分区下 fencing 是否生效，并借助 timeline / LSN 比较安全确认唯一主库，最终输出脑裂风险判定与人工处置建议。本技能**只检测、只建议，绝不自动执行任何切换或配置变更**。

## 适用场景

- 网络抖动 / 网络分区恢复后，对集群状态进行一致性核验；
- 怀疑出现多主冲突（多节点均可写）时的排查与取证；
- 计划内或故障切换完成后，确认集群中仅存在唯一主库；
- 定期巡检：核查 witness / etcd / raft 仲裁健康与 fencing 有效性。


## 触发话术
- "网络抖动后确认是否脑裂"
- "确认集群里只有唯一主库"
- "多主冲突排查"
## 禁用场景

- 需要自动执行故障切换（failover / promote）的应急处置；
- 需要修改 repmgr 或数据库配置、调整复制参数；
- 需要重启 / 关闭数据库实例或操作系统；
- 需要终止进程、kill 会话或强制隔离节点；
- 任何会改动集群角色或数据状态的操作。

## 核心能力

1. **多 primary 检测**：通过 `repmgr cluster show`、`repmgr.show_nodes()` 判定是否出现 ≥2 个可写主库（多主冲突）。
2. **仲裁节点状态核验**：查看 `repmgr witness show` 及 etcd / raft 健康，判断能否形成唯一主库共识。
3. **网络分区防护（fencing）核查**：结合 `sys_stat_replication` 确认失联节点是否已被隔离、是否存在双写可达的分裂网络域。
4. **唯一主库确认（timeline / LSN 比较）**：通过 `sys_control_checkpoint()` 与 `repmgr.nodes` 比较 timeline 单调性与 LSN 包含关系，定位权威主库与历史分支。
5. **风险判定与人工处置建议**：汇总上述信号给出风险等级，并输出必须由人工确认后再执行的操作清单。

## 入参说明

- **instance_host**（必填，string，默认空）：Kingbase 实例地址。进行脑裂检测时，建议逐一提供集群**每个节点**的 host/port，避免单点视角误判。
- **instance_port**（可选，integer，默认 54321）：Kingbase 实例端口。
- **提示**：脑裂检测依赖「全集群视角」。请在调用时补充各节点的连接信息（host、port、可连接的只读账号），以便对主库、备库、witness/仲裁节点分别执行只读检查。

## 输出示例

在集群每个节点上分别执行以下只读命令进行取证（以 repmgr / ksql 为例）：

```bash
# 只读：查看集群整体角色分布
repmgr cluster show

# 只读：查看 witness 仲裁节点状态
repmgr witness show
```

```sql
-- 只读：复制状态与 LSN 进度
SELECT application_name, state, sync_state,
       sent_lsn, write_lsn, flush_lsn, replay_lsn
  FROM sys_stat_replication;

-- 只读：控制文件检查点（取 timeline / LSN）
SELECT timeline_id, checkpoint_lsn, redo_lsn
  FROM sys_control_checkpoint();
```

示例输出（虚构但合理）：

```
$ repmgr cluster show
 ID | Name  | Role    | Status    | Upstream | Location | Priority | Timeline
----+-------+---------+-----------+----------+----------+----------+---------
 1  | node1 | primary | * running |          | default  | 100      | 3
 2  | node2 | primary |   running |          | default  | 100      | 3   <-- 异常：出现第二个 primary
 3  | node3 | witness | * running | node1    | default  | 0        | n/a

$ repmgr witness show
Witness node details:
  Node ID: 3
  Status : running
  Quorum : LOST   <-- 仲裁多数派丢失

sys_stat_replication (node1):
 application_name | state  | sync_state | flush_lsn
------------------+--------+------------+-----------
 node3            | stream | async      | 0/4012C80

sys_control_checkpoint (node1): timeline_id=3, checkpoint_lsn=0/4012C80
sys_control_checkpoint (node2): timeline_id=3, checkpoint_lsn=0/3F9A100  <-- LSN 与 node1 分叉
```

解读：出现两个 `primary` 且 `node2` 的 LSN 与 `node1` 互不包含（分叉），同时 witness 仲裁多数派丢失 —— **高风险（疑似脑裂）**，需人工按处置清单隔离分歧节点并确认唯一主库。

## 安全边界

- **安全等级：`query`** —— 本技能仅执行只读 SQL 与 repmgr 只读状态命令，不涉及任何写库、配置变更或进程控制。
- **仅检测与建议**：输出脑裂风险判定与人工处置建议，所有实际处置（切换、降级、重加入等）必须由具备权限的人员在确认后手动执行。
- **禁用操作**：不自动 failover/promote、不修改集群配置、不重启/关闭实例、不 kill/终止进程、不执行 repmgr 改状态命令（如 standby switchover/failover/promote/node rejoin）。

## 版本记录

v1.0.0 | 2026-07-24 | 初始版本
