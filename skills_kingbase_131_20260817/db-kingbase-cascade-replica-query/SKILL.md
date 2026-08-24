---
name: db-kingbase-cascade-replica-query
description: "Kingbase 级联备库（cascading standby）拓扑与状态查询技能。核心能力：通过 repmgr.nodes 的 upstream_node_id 识别级联链路、逐跳核查 WAL 接收/重放进度与复制延迟、评估多跳延迟叠加。适用场景：级联复制架构巡检、级联备库延迟定位、级联断链排查。禁用场景：不调整复制参数、不执行切换、不重启节点、不重建备库。"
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

> 负责 Kingbase 级联备库拓扑与状态查询：仅查询、不修改复制参数、不调整参数、不重启实例、不执行切换、不重建备库。

## 〇、Kingbase 配置与命名说明

> ⚠️ **关键差异**：Kingbase 系统视图使用 `sys_` 前缀，命令行工具为 `ksql`，主配置文件为 `kingbase.conf`。级联流复制机制本身与 PostgreSQL 一致，但所有系统视图/函数需替换为 `sys_` 前缀。

| 用途 | Kingbase 命名 | PostgreSQL 命名 |
|-----|-------------|----------------|
| WAL 接收状态 | `sys_stat_wal_receiver` | `pg_stat_wal_receiver` |
| 复制发送状态 | `sys_stat_replication` | `pg_stat_replication` |
| 恢复态判断 | `sys_is_in_recovery()` | `pg_is_in_recovery()` |
| 当前 WAL LSN | `sys_current_wal_lsn()` | `pg_current_wal_lsn()` |
| 最近接收 LSN | `sys_last_wal_receive_lsn()` | `pg_last_wal_receive_lsn()` |
| 最近重放 LSN | `sys_last_wal_replay_lsn()` | `pg_last_wal_replay_lsn()` |
| LSN 差值 | `sys_wal_lsn_diff()` | `pg_wal_lsn_diff()` |

---

## 一、推理框架：级联备库核查链

```
[开始] 获取目标节点连接(instance_host / port / db_name)
   │
   ▼
[步骤1] 识别级联拓扑
   │       repmgr.nodes: upstream_node_id 指向另一个 standby(而非 primary)
   │       └─ 形成 primary → 中间 standby → 级联 standby 链路
   ▼
[步骤2] 核查中间 standby 的接收端
   │       在中间 standby 查 sys_stat_wal_receiver(conninfo 指向 primary)
   │       + sys_stat_replication(向下游级联 standby 发送)
   ▼
[步骤3] 核查级联 standby 的接收端
   │       在级联 standby 查 sys_stat_wal_receiver
   │       └─ conninfo 指向【中间 standby】，而非 primary（关键判定）
   ▼
[步骤4] 逐跳延迟测量
   │       primary→中间: sys_stat_replication.replay_lsn 差
   │       中间→级联: 级联端 sys_stat_wal_receiver 接收进度差
   ▼
[步骤5] 多跳延迟叠加与断链风险
   │       └─ 总延迟 = 各跳延迟之和；中间节点宕机→级联孤儿
   ▼
[结束] 输出级联拓扑与逐跳延迟(不修改)
```

> **关键认知**：主库的 `sys_stat_replication` **只显示直接子节点**。级联 standby 连接的是中间 standby，不会出现在主库的发送列表中——这是级联架构最易被忽略的盲点，必须逐节点查询。

---

## 二、诊断步骤（全部只读）

### 步骤 1：识别级联拓扑

```sql
-- 找出上游指向其他 standby 的级联节点（只读）
SELECT s.node_id   AS standby_id,
       s.node_name AS standby_name,
       s.upstream_node_id,
       u.node_name AS upstream_name,
       u.type      AS upstream_type
FROM repmgr.nodes s
JOIN repmgr.nodes u ON u.node_id = s.upstream_node_id
WHERE s.type = 'standby'
ORDER BY s.node_id;
```

若 `upstream_type = 'standby'`，说明该节点为级联备库。

### 步骤 2：中间 standby 收发两侧

```sql
-- 在【中间 standby】上：接收端(conninfo 指向 primary)
SELECT status, conninfo, received_lsn, latest_end_lsn
FROM sys_stat_wal_receiver;

-- 在【中间 standby】上：发送端(向下游级联 standby)
SELECT application_name, state, sync_state,
       sent_lsn, replay_lsn,
       sys_wal_lsn_diff(sent_lsn, replay_lsn) AS replay_lag_bytes
FROM sys_stat_replication;
```

### 步骤 3：级联 standby 接收端

```sql
-- 在【级联 standby】上：conninfo 应指向中间 standby(关键判定)
SELECT status, conninfo, received_lsn, latest_end_lsn,
       sys_last_wal_replay_lsn() AS replay_lsn
FROM sys_stat_wal_receiver;

-- 确认角色
SELECT sys_is_in_recovery() AS is_standby;
```

### 步骤 4：逐跳延迟测量

```sql
-- 中间 standby 侧：其自身重放滞后(相对 primary)
SELECT sys_wal_lsn_diff(sys_current_wal_lsn(), sys_last_wal_replay_lsn()) AS mid_replay_lag
FROM sys_stat_wal_receiver;

-- 级联 standby 侧：其接收滞后(相对中间 standby 发送)
-- 用级联端 received_lsn 与中间 standby 的 sent_lsn 比较
SELECT received_lsn, latest_end_lsn,
       status
FROM sys_stat_wal_receiver;
```

### 步骤 5：断链风险

```sql
-- 中间 standby 是否已失联(其下方级联将成孤儿)
SELECT node_id, node_name, type, active, last_seen
FROM repmgr.nodes
WHERE type = 'standby'
ORDER BY node_id;
```

---

## 三、Kingbase 与 PostgreSQL 流复制差异要点

1. **机制一致、前缀不同**：级联流复制（cascading streaming）行为与 PG 完全相同，WAL 由中间 standby 转发给下级；所有视图/函数使用 `sys_` 前缀。
2. **同步提交与级联**：`synchronous_standby_names` 仅对已直接连主库的同步备生效；级联备库处于更下游，其延迟会叠加进 RPO，规划同步复制时须注意多跳放大。
3. **版本支持**：Kingbase V8R6 与 V9 均支持级联流复制；`sys_stat_wal_receiver` 列在 V9 更丰富（written_lsn/flushed_lsn），V8R6 用 received_lsn，查询需做版本适配。
4. **读写分离集群**：Kingbase 读写分离集群的只读节点也可能以级联方式挂载，巡检时同样适用本技能逐跳核查。

---

## 四、输出解读与阈值

| 指标 | 健康 | 关注 | 风险 |
|------|------|------|------|
| 级联链路完整 | 中间+级联均 online | 中间短暂抖动 | 中间宕机→级联孤儿 |
| 中间→级联延迟 | < 5s | 5~30s | > 30s |
| 级联接收 status | `streaming` | 其他短暂态 | 长时间非 streaming |
| 总延迟(多跳叠加) | 各跳之和 < 10s | 10~60s | > 60s |

要点：
- 主库 `sys_stat_replication` 看不到级联备库，必须逐节点查 `sys_stat_wal_receiver.conninfo` 确认上游。
- 中间 standby 是单点：其故障会使下游全部级联节点失去 WAL 源。
- 多跳延迟具有叠加性，评估 RPO 时按链路总延迟计。

---

## 五、能力边界与关联技能

- **与 replica-status-panorama 的边界**：replica-status-panorama 关注主库直接复制链路（primary→standby）；本技能专攻级联（standby→standby）逐跳拓扑，互为补充。
- **与 replica-delay-check 的边界**：延迟根因分析交给 replica-delay-check；本技能只做级联拓扑识别与逐跳延迟测量。
- **与 repmgr-status-detail 的边界**：节点角色元数据见 repmgr-status-detail；本技能聚焦级联 WAL 收发链路。
- **禁用**：不调整 `wal_level`/`max_wal_senders` 等参数、不执行切换、不重启、不以 `repmgr standby clone` 重建备库。

---

## 六、异常处理

- 单实例或无级联：输出普通主备/单实例状态，提示未发现级联节点。
- 中间 standby 失联：标记级联链路断裂风险，建议核查中间节点。
- 版本列差异：缺失列标记 unknown 继续。
- 本技能为 `safe_level: query`，仅查询，不执行任何变更。
