# Kingbase 主备复制状态全景

## 能力简介

`db-kingbase-replica-status-panorama` 是一个 **纯只读** 的 KingbaseES 主备复制状态全景诊断技能。它以"自顶向下、逐层确认"的推理链，将主库发送侧、备库接收/重放侧、repmgr 集群拓扑、复制槽与 WAL 归档进度汇聚成一份"主备状态全景快照"，帮助运维与 DBA 在不改动任何数据库对象的前提下，快速判断复制链路的健康度。

技能安全等级为 `query`：仅执行只读 SELECT 与 repmgr 只读状态命令，**不修改配置、不调整参数、不停止实例、不执行切换**。

## 适用场景

- 复制健康度日常巡检（周期性观察延迟与堆积趋势）；
- 故障排查前置：在问题定位前先获取主备实时快照；
- 扩容 / 切换前的状态确认：确认当前拓扑与链路是否正常，为后续动作提供基线；
- 复制延迟突增、备库落后的快速定性分析。


## 触发话术
- "给我看主备复制全景状态"
- "复制健康度巡检"
- "切换前确认复制拓扑与链路"
## 禁用场景

- 修改复制配置（如 `synchronous_standby_names`、复制槽增删）；
- 执行 repmgr 改变节点角色或集群状态的命令（如切换、提升、重加入等）；
- 调整任何数据库运行参数（含配置文件改动）；
- 停止或重新启动数据库实例；
- 任何数据写入、DDL/DCL 变更操作。

## 核心能力

1. **拓扑全景**：通过 `repmgr cluster show` 与 `repmgr.nodes` / `repmgr.show_nodes`，呈现集群成员、角色（primary/standby/witness）与上游关系。
2. **主库发送侧**：查询 `sys_stat_replication`，呈现每个 standby 的连接、状态、同步/异步（`sync_state`）、`sent/write/flush/replay_lSN` 及重放延迟。
3. **备库接收/重放侧**：查询 `sys_stat_wal_receiver` / `sys_wal_receiver`，呈现 WAL 接收状态、进度 LSN 与是否处于 streaming。
4. **复制槽与 WAL 堆积**：查询 `sys_replication_slots` 与 `sys_current_wal_lsn()` / `sys_control_checkpoint()`，量化槽保留量，预警 WAL 膨胀。
5. **WAL 归档进度**：查询 `sys_stat_archiver`，观察归档成功/失败计数与最近归档时间。
6. **健康度汇总**：结合上述五层输出"主备状态全景快照"，并对照告警阈值给出风险判定。

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| `instance_host` | string | 是 | `""` | Kingbase 实例地址（IP 或主机名），用于建立只读连接。 |
| `instance_port` | integer | 否 | `54321` | Kingbase 实例端口，缺省为 `54321`。 |

> 技能仅使用上述参数完成只读连接；不采集、不持久化任何口令等敏感凭据。

## 输出示例

通过 ksql 对主库执行一段只读查询，快速获取发送侧与复制槽快照：

```bash
ksql -h 10.20.30.40 -p 54321 -U monitor -d test \
  -c "SELECT application_name, state, sync_state,
              pg_size_pretty(pg_wal_lsn_diff(sent_lsn, replay_lsn)) AS replay_lag_bytes,
              replay_lag
       FROM sys_stat_replication
       ORDER BY application_name;"
```

一段虚构但合理的示例输出：

```
 application_name |  state   | sync_state | replay_lag_bytes | replay_lag
------------------+----------+------------+-------------------+------------
 standby_node2    | streaming| sync       | 128 kB            | 00:00:00.012
 standby_node3    | streaming| async      | 4 MB             | 00:00:01.340
(2 rows)
```

配合只读状态命令查看拓扑：

```
$ repmgr cluster show
 ID | Name           | Role    | Status    | Upstream       | Location
----+----------------+---------+-----------+----------------+----------
 1  | primary_node1  | primary | * running |                | default
 2  | standby_node2  | standby |   running | primary_node1  | default
 3  | standby_node3  | standby |   running | primary_node1  | default
```

## 安全边界

- **安全等级**：`query`（只读）。
- **仅执行**：只读 `SELECT` 查询（系统视图/函数）与 repmgr 只读状态命令（`repmgr cluster show` / `standby show` / `node check` / `witness show`）。
- **不执行**：数据定义/控制语言、无条件的删除或更新、参数调整、角色或权限变更、终止后端进程的函数调用、停止或重新启动实例、repmgr 改变节点角色或集群状态的命令（如切换、提升、重加入等）。
- **不含**：任何明文口令、任何会修改数据库状态或配置的操作。
- 本技能职责是"看"，不是"改"；如发现异常仅做呈现与预警，所有变更动作交由对应变更类技能或人工执行。

## 版本记录

v1.0.0 | 2026-07-24 | 初始版本
