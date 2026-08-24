---
name: "db-kingbase-replica-status-panorama"
description: "Kingbase主备复制状态全景查看技能。核心能力：全景呈现主库sys_stat_replication、备库sys_stat_wal_receiver/sys_wal_receiver、repmgr集群成员与角色、复制槽清单与WAL归档进度，输出主备状态快照。适用场景：复制健康度巡检、故障排查前置、扩容/切换前状态确认。禁用场景：不修改复制配置、不执行切换、不调整参数。"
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

> 负责 Kingbase 主备复制状态全景呈现：仅查询、不修改任何数据库对象、不调整参数、不重启实例、不执行切换。

## 一、推理框架：复制状态全景诊断链

```
┌─────────────────────────────────────────────────────────────┐
│  复制状态全景诊断链（纯只读，自顶向下逐层确认）              │
└─────────────────────────────────────────────────────────────┘

  第 0 步  确认目标实例与连接可达（instance_host / instance_port）
            │
            ▼
  第 1 步  【确认拓扑】repmgr cluster show / repmgr.nodes
            —— 集群有哪些成员？谁是 primary，谁是 standby，角色是否健康？
            │
            ▼
  第 2 步  【主库发送侧】sys_stat_replication
            —— 主库是否建立了发送进程？状态 streaming？
               同步还是异步（sync_state）？sent/write/flush/replay LSN 走到哪？
            │
            ▼
  第 3 步  【备库接收/重放侧】sys_stat_wal_receiver / sys_wal_receiver
            —— 备库是否在接收 WAL？received/replayed LSN 进度？
               延迟（replay_lag）多大？是否处于 streaming？
            │
            ▼
  第 4 步  【复制槽与 WAL 堆积】sys_replication_slots / sys_control_checkpoint()
            —— 槽是否 active？restart_lsn 与当前 WAL 的差距（堆积量）？
               WAL 归档进度是否正常（checkpoint redo LSN 与当前 LSN）？
            │
            ▼
  第 5 步  【汇总健康度】结合上述四层，输出"主备状态全景快照"
            —— 拓扑正常？发送/接收/重放链路通畅？延迟与堆积是否越界？
```

诊断原则：先拓扑后细节、先主库后备库、先链路后堆积；任一层异常即可定位薄弱环节。

## 二、诊断步骤

> 所有步骤均为只读操作：只读 SELECT 或 repmgr 只读状态命令（cluster show / standby show / node check / witness show）。

### 步骤 1：确认连接与实例角色

确认目标实例可连接，并初步判断其为 primary 还是 standby：

```sql
-- 判断当前实例角色
SELECT sys_is_in_recovery() AS is_standby;
-- 查看实例基本信息（只读）
SELECT version();
```

若 `sys_is_in_recovery()` 返回 `t`，当前为备库；返回 `f` 为主库。

### 步骤 2：确认复制拓扑（repmgr）

从集群任一可见节点确认成员与角色（只读 shell 状态命令）：

```
repmgr cluster show
```

若需补充细节，可只读查询 repmgr 元数据视图：

```sql
-- 集群节点清单与角色（只读）
SELECT node_id, node_name, type, upstream_node_id, location, active, priority
FROM repmgr.nodes;

-- 更友好的节点状态视图（只读）
SELECT * FROM repmgr.show_nodes;
```

### 步骤 3：主库发送侧检查（sys_stat_replication）

在 **primary** 上执行，查看向各备库的 WAL 发送状态：

```sql
-- 主库发送侧全景（只读）
SELECT pid,
       usename,
       application_name,
       client_addr,
       state,
       sync_state,
       sent_lsn,
       write_lsn,
       flush_lsn,
       replay_lsn,
       pg_size_pretty(pg_wal_lsn_diff(sent_lsn, replay_lsn)) AS replay_lag_bytes,
       write_lag,
       flush_lag,
       replay_lag
FROM sys_stat_replication
ORDER BY application_name;
```

字段解读：`state` 应为 `streaming`；`sync_state` 标识同步（`sync`）或异步（`async`/`potential`）；`replay_lag` 为备库重放滞后时间。

### 步骤 4：备库接收/重放侧检查（sys_stat_wal_receiver / sys_wal_receiver）

在 **standby** 上执行，查看 WAL 接收与重放进度：

```sql
-- 备库 WAL 接收状态（只读）
SELECT pid,
       status,
       receive_start_lsn,
       received_lsn,
       latest_end_lsn,
       last_msg_send_time,
       last_msg_receipt_time,
       conninfo,
       slot_name
FROM sys_stat_wal_receiver;
```

```sql
-- 备库 WAL 接收器详情（只读，部分版本提供）
SELECT * FROM sys_wal_receiver;
```

重点关注：`status` 是否为 `streaming`；`received_lsn` 与最新 `latest_end_lsn` 的差距。

### 步骤 5：复制槽与 WAL 堆积检查（sys_replication_slots）

在 **primary** 上执行，检查复制槽是否堆积（堆积会撑大主库 WAL）：

```sql
-- 复制槽清单与保留量（只读）
SELECT slot_name,
       plugin,
       slot_type,
       active,
       restart_lsn,
       confirmed_flush_lsn,
       pg_size_pretty(pg_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn)) AS retained_bytes
FROM sys_replication_slots
ORDER BY retained_bytes DESC NULLS LAST;
```

```sql
-- 当前 WAL 位置与最近检查点（只读，用于评估 WAL 归档进度）
SELECT sys_current_wal_lsn() AS current_wal_lsn;

SELECT checkpoint_redo        AS last_checkpoint_redo_lsn,
       checkpoint_time
FROM sys_control_checkpoint();
```

```sql
-- WAL 归档器统计（只读）
SELECT archived_count,
       last_archived_wal,
       last_archived_time,
       failed_count,
       last_failed_wal
FROM sys_stat_archiver;
```

### 步骤 6：汇总健康度（输出全景快照）

将上述 5 层结果拼接为一份"主备状态全景快照"，至少包含：

- 拓扑：成员数、primary 名称、standby 列表、有无 witness；
- 发送侧：每个 standby 的 state / sync_state / replay_lag；
- 接收侧：每个 standby 的 status / received_lsn 进度；
- 复制槽：active 状态、最大 retained_bytes；
- WAL 归档：archived_count 与 failed_count，最近归档时间。

## 三、输出解读

### 关键指标与告警阈值

| 指标 | 健康 | 关注 | 风险（告警） |
|------|------|------|--------------|
| 复制状态 state / status | `streaming` | 其他短暂状态 | 长时间非 `streaming` |
| 重放延迟 replay_lag | < 5s | 5s ~ 30s | **> 30s** |
| 重放字节差 replay_lag_bytes | < 100MB | 100MB ~ 1GB | **> 1GB** |
| 复制槽堆积 retained_bytes | < 1GB | 1GB ~ 10GB | **> 10GB** |
| WAL 归档 failed_count | 0 增长 | 偶发失败 | **持续失败 / 不增长** |
| 拓扑角色 | 唯一 primary，standby 正常 | witness 缺失 | 双 primary / 角色异常 |

### 解读要点

1. **拓扑唯一性**：`repmgr cluster show` 必须有且仅有一个 primary；出现两个 primary 即疑似脑裂，需立即核查（本技能仅发现，不处理）。
2. **链路通畅性**：主库 `state=streaming` 且备库 `status=streaming` 同时成立，复制链路才视为通畅。
3. **延迟定位**：若 `replay_lag` 偏大但 `write/flush_lag` 小，说明瓶颈在备库重放（如大事务 / 单线程回放）；若 `sent_lsn` 与 `replay_lsn` 差距同步拉大，说明网络或备库整体落后。
4. **堆积风险**：`retained_bytes` 持续增长而无上限，会撑爆主库 WAL 分区；发现堆积优先确认对应 standby 是否掉线。
5. **归档连续性**：`failed_count` 持续增长或 `last_archived_time` 长时间不更新，说明归档链路异常，影响 PITR 能力。

## 四、安全边界

- **安全等级**：`safe_level: query` —— 本技能只执行**只读查询与只读状态命令**，不执行任何写操作、配置变更或运维变更。
- **仅允许的操作**：
  - 只读 SQL：`SELECT ...`（`sys_stat_replication`、`sys_stat_wal_receiver`、`sys_wal_receiver`、`sys_replication_slots`、`repmgr.nodes`、`repmgr.show_nodes`、`sys_control_checkpoint()`、`sys_current_wal_lsn()`、`sys_stat_archiver` 等）；
  - 只读 shell 状态命令：`repmgr cluster show`、`repmgr standby show`、`repmgr node check`、`repmgr witness show`。
- **明确禁用的场景（红线）**：
  - 不执行任何数据定义语言（建、改、删数据库对象）或清空表的操作；
  - 不执行任何无条件的删除或更新数据操作；
  - 不通过任何方式调整数据库运行参数；
  - 不执行权限授予或回收、不赋予或移除高级特权；
  - 不调用终止后端进程的系统函数；
  - 不出现任何带明文的凭据；
  - 不停止或重新启动数据库实例；
  - 不执行 repmgr 改变节点角色或集群状态的命令（如切换、提升、重加入等）。
- **说明**：本技能用于"看"，不用于"改"；任何切换、参数调整、拓扑变更均不在本技能职责范围内。
