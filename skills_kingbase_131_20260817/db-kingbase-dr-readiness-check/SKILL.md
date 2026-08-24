---
name: "db-kingbase-dr-readiness-check"
description: "Kingbase容灾(DR)就绪度评估技能。核心能力：评估备份策略可用性、归档模式生效情况、standby存在性与同步状态、RPO估算、容灾演练准备度与切换预案就绪度，输出就绪度评分与缺口清单。适用场景：容灾建设验收、演练前自查、定期容灾巡检。禁用场景：不执行备份、不执行切换、不修改配置。"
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

> 负责 Kingbase 容灾就绪度评估：仅查询、不执行备份、不修改任何配置、不执行切换、不重启实例。

## 一、推理框架：容灾就绪度评估链

本技能采用"由底向上、逐层收敛"的容灾就绪度评估链。每一层为下一层的前提，任一层缺失或不达标都会向下传导并拉低最终评分。推理顺序如下（框线流程，均为只读判断）：

```
┌─────────────────────────────────────────────────────────────────┐
│  输入参数：instance_host + instance_port（只读连接目标主库/可写节点） │
└───────────────────────────────┬─────────────────────────────────┘
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  ① 备份可用性评估                                                  │
│     sys_rman 目录元数据 / sys_basebackup 能力查询                  │
│     判断：是否存在有效、可恢复的备份集？最近一次成功备份时间？       │
└───────────────────────────────┬─────────────────────────────────┘
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  ② 归档模式生效评估                                                │
│     archive_mode / archive_command / wal_level 取值               │
│     判断：WAL 归档是否真正开启且命令有效？                         │
└───────────────────────────────┬─────────────────────────────────┘
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  ③ standby 存在与同步状态                                          │
│     sys_stat_replication / sys_replication_slots / repmgr 节点    │
│     判断：是否存在 ≥1 个备库？同步(sync)还是异步(async)？存活？     │
└───────────────────────────────┬─────────────────────────────────┘
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  ④ RPO 估算                                                        │
│     主备 LSN 差值 + replay_lag 换算                                 │
│     判断：当前数据丢失窗口（秒/字节）是否在可接受区间？             │
└───────────────────────────────┬─────────────────────────────────┘
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  ⑤ 演练与切换预案就绪度                                            │
│     repmgr.events 演练记录 / witness 与仲裁节点 / 预案文档          │
│     判断：最近演练时间？是否有见证/etcd 仲裁防脑裂？预案是否可落地？ │
└───────────────────────────────┬─────────────────────────────────┘
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  ⑥ 就绪度评分与缺口清单                                            │
│     按权重聚合 ①~⑤，输出 0~100 分 + 缺口项 + 修复建议              │
└─────────────────────────────────────────────────────────────────┘
```

评估链原则：
- 任何一层为"缺失/不可用"时，不再假设其上层的连续性，对应分项计 0 并标记为致命缺口。
- 只读优先：所有判断均通过 SELECT 系统视图或只读状态命令完成，不改变实例任何状态。

## 二、诊断步骤

以下步骤全部为只读操作。涉及查库的步骤将只读 SQL 放入 `sql` 代码块；涉及集群状态的直接给出只读 shell 状态命令。

**步骤 1：确认连接目标与基本参数（只读）**

```sql
SELECT name, setting
FROM sys_settings
WHERE name IN ('server_version','wal_level','cluster_name','hot_standby');
```

**步骤 2：评估备份可用性（①）**

只读查询 `sys_rman` 备份目录元数据（在 catalog 库内以只读 SELECT 查看备份清单；若 catalog 不可直接查，则使用只读状态命令 `sys_rman show`）：

```sql
-- 在 sys_rman catalog 库中查看备份集（只读 SELECT，示例视图名以实际 catalog 配置为准）
SELECT backup_id, backup_type, start_time, end_time, status
FROM sr_backup
ORDER BY start_time DESC
LIMIT 10;
```

只读状态命令（非备份/恢复执行）：

```bash
sys_rman --config=/var/lib/kingbase/sys_rman.conf show
```

同时确认基础备份能力可用（只读查询，不实际发起备份）：

```sql
SELECT name, setting
FROM sys_settings
WHERE name IN ('data_directory','max_wal_senders');
```

**步骤 3：评估归档模式生效（②）**

```sql
SELECT name, setting, pending_restart
FROM sys_settings
WHERE name IN ('archive_mode','archive_command','wal_level');
```

可选：确认最近一次检查点已推进（只读函数，不触发任何写）：

```sql
SELECT * FROM sys_control_checkpoint();
```

**步骤 4：评估 standby 存在与同步状态（③）**

```sql
SELECT application_name,
       state,
       sync_state,
       client_addr,
       sent_lsn,
       write_lsn,
       flush_lsn,
       replay_lsn,
       write_lag,
       flush_lag,
       replay_lag
FROM sys_stat_replication;
```

查看复制槽是否健康（避免槽堆积导致主库 WAL 膨胀）：

```sql
SELECT slot_name, slot_type, active, restart_lsn, confirmed_flush_lsn, wal_status
FROM sys_replication_slots;
```

通过 repmgr 视图确认集群节点拓扑（只读）：

```sql
SELECT node_id, node_name, type, active, priority, conninfo
FROM repmgr.nodes
ORDER BY node_id;
```

只读状态命令：

```bash
repmgr cluster show
repmgr node check
repmgr standby show
repmgr witness show
```

**步骤 5：估算 RPO（④）**

基于主备 LSN 差值与 replay_lag 估算当前数据丢失窗口：

```sql
SELECT application_name,
       sync_state,
       pg_current_wal_lsn()                       AS primary_lsn,
       replay_lsn                                 AS standby_replay_lsn,
       pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) AS bytes_behind,
       replay_lag
FROM sys_stat_replication;
```

RPO 时间口径说明：
- `replay_lag` 为备库重放滞后于主库的时间间隔，直接反映最大可能数据丢失时间（RPO 上界）。
- `bytes_behind` 为字节级滞后，可用于换算网络/磁盘吞吐压力。

**步骤 6：评估演练与切换预案就绪度（⑤）**

查询最近一次演练/切换事件记录（repmgr.events 只读）：

```sql
SELECT event_timestamp, node_id, event_type, details
FROM repmgr.events
WHERE event_type IN ('repmgrd_failover_promote','standby_switchover','standby_promote','repmgrd_failover_follow')
ORDER BY event_timestamp DESC
LIMIT 10;
```

确认是否具备防脑裂仲裁节点（witness / etcd 仲裁）：

```sql
SELECT node_id, node_name, type, active
FROM repmgr.nodes
WHERE type IN ('witness','primary','standby');
```

**步骤 7：聚合评分与生成缺口清单（⑥）**

将 ①~⑤ 各分项按权重计分（见"三、输出解读"），汇总为 0~100 的就绪度总分，并列出未达标项作为缺口清单（含严重级别与修复建议）。

## 三、输出解读

### 就绪度总分构成（权重）

| 检查项 | 权重 | 满分条件 |
| --- | --- | --- |
| ① 备份可用性 | 20% | 存在可恢复备份集，且最近成功备份在 SLA 窗口内 |
| ② 归档模式生效 | 15% | `archive_mode=on` 且 `archive_command` 非空有效，`wal_level=replica` |
| ③ standby 存在与同步 | 25% | 存在 ≥1 个存活备库；有 sync 备库额外加分 |
| ④ RPO 估算 | 20% | RPO 实测 ≤ 业务阈值（默认 60s） |
| ⑤ 演练与切换预案 | 20% | 近 90 天有演练记录，且存在 witness/etcd 仲裁 |

### 告警阈值（关键扣分点）

- **复制延迟**：`replay_lag > 60s` 开始梯度扣减 RPO 分项；`replay_lag > 300s` 判定 RPO 不可接受（该项计 0）。
- **备库缺失**：无任何存活 standby → ③ 计 0，并标记"致命缺口"。
- **归档未生效**：`archive_mode != on` 或 `archive_command` 为空 → ② 计 0（PITR 能力丧失）。
- **备份缺失/不可用**：无成功备份记录或备份集不可恢复 → ① 计 0（无兜底恢复手段）。
- **无仲裁**：无 witness 且无 etcd 仲裁 → ⑤ 预案分扣半（脑裂风险）。
- **长期未演练**：距上次演练 > 180 天 → ⑤ 演练分扣半。

### 就绪度分级建议

- **≥ 90 分**：就绪，可进入投产/验收。
- **70~89 分**：基本就绪，限期整改缺口项。
- **< 70 分**：未就绪，禁止投产，优先修复致命缺口。

## 四、安全边界

- **安全等级 `safe_level: query`**：本技能仅执行只读查询与只读状态命令，不修改目标实例的任何数据、配置或运行状态。
- **仅允许的操作**：
  - 只读 `SELECT` 系统视图/函数（`sys_stat_replication`、`sys_replication_slots`、`sys_control_checkpoint()`、`repmgr.nodes`、`repmgr.events`、`sys_settings` 等）。
  - 只读集群状态命令：`repmgr cluster show`、`repmgr node check`、`repmgr standby show`、`repmgr witness show`、`sys_rman show`（仅查看，不备份/恢复）。
- **明确禁用的场景**：
  - 不执行任何 DDL / DCL（无建表、改表、授权、回收等操作）。
  - 不修改实例参数（不使用任何参数变更手段）。
  - 不重启、不关机实例。
  - 不执行任何主备角色切换、故障切换或节点重新加入等改变集群角色状态的操作。
  - 不执行任何备份集创建或实例恢复动作。
  - 不终止任何后端连接、不暴露任何明文口令。
