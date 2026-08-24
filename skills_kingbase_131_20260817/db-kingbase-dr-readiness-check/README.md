# Kingbase 容灾就绪度检查

## 能力简介

`db-kingbase-dr-readiness-check` 是一个 **只读（safe_level: query）** 的 KingbaseES 容灾（DR）就绪度评估技能。它通过查询系统视图与只读集群状态命令，对目标实例的容灾能力进行非侵入式体检，并输出 **0~100 分的就绪度评分** 与 **缺口清单**。本技能不执行备份、不执行切换、不修改任何配置、不重启实例，适合在验收、演练前自查与定期巡检场景中使用。

## 适用场景

- 容灾建设完成后的 **验收评估**：确认备份、归档、备库、预案是否齐备。
- 切换/容灾 **演练前的自查**：演练前确认当前复制延迟、备库健康度是否达标。
- **定期容灾巡检**：周期性评估 RPO 是否漂移、最近演练是否超期。
- 架构评审中的容灾能力基线核查。


## 触发话术
- "评估一下这个库的容灾就绪度"
- "容灾演练前帮我自查"
- "容灾建设验收打分"
## 禁用场景

- 需要 **实际执行备份/恢复** 的场景（本技能仅查看备份元数据，不发起备份或恢复）。
- 需要 **实际执行主备角色切换或节点重新加入** 的场景。
- 需要 **修改实例配置参数** 或 **调整复制拓扑** 的场景。
- 需要 **新建/剔除备库、调整复制槽** 等变更操作。

## 核心能力

技能围绕以下六项检查展开，逐层收敛形成评分：

1. **备份可用性**：查询 `sys_rman` 备份目录元数据（或 `sys_rman show` 只读状态），确认存在可恢复的备份集及最近成功备份时间。
2. **归档模式生效**：核查 `archive_mode`、`archive_command`、`wal_level` 是否真正生效，保障 PITR 能力。
3. **standby 存在与同步状态**：通过 `sys_stat_replication`、`sys_replication_slots` 与 `repmgr.nodes` 确认是否存在 ≥1 个存活备库，及其同步（sync）/异步（async）属性。
4. **RPO 估算**：基于主备 LSN 差值（`pg_wal_lsn_diff`）与 `replay_lag` 换算当前数据丢失窗口。
5. **容灾演练准备度**：查询 `repmgr.events` 获取最近演练/切换记录，评估演练新鲜度。
6. **故障切换预案就绪度**：确认是否存在 witness / etcd 仲裁节点，评估防脑裂与切换自动化能力。

最终输出：就绪度总分（0~100）、各分项得分、缺口清单（含严重级别与修复建议）。

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
| --- | --- | --- | --- | --- |
| `instance_host` | string | 是 | 空 | Kingbase 实例地址（主机名或 IP），只读连接目标（建议连接主库/可写节点以观察复制全貌）。 |
| `instance_port` | integer | 否 | 54321 | Kingbase 实例端口，默认 54321。 |

## 输出示例

以只读账户连接目标实例，查看当前主备复制与 RPO 估算（仅查询，不产生任何副作用）：

```bash
ksql -h 10.0.0.11 -p 54321 -U dr_check -d kingbase -c \
"SELECT application_name, sync_state, \
        pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) AS bytes_behind, \
        replay_lag \
 FROM sys_stat_replication;"
```

虚构但合理的示例输出：

```
 application_name | sync_state | bytes_behind |   replay_lag
------------------+------------+--------------+-----------------
 standby_node_2   | sync       |         8192 | 00:00:00.012345
 standby_node_3   | async      |       262144 | 00:00:00.480123
(2 rows)
```

解读：存在 1 个同步备库与 1 个异步备库，复制延迟均远低于 60s 阈值，RPO 估算健康。若 `replay_lag` 持续大于 60s，则 RPO 分项开始扣分。

## 安全边界

- **安全等级：`query`**。本技能仅执行只读 SQL（`SELECT` 系统视图/函数）与只读集群状态命令（`repmgr cluster show` / `repmgr node check` / `repmgr standby show` / `repmgr witness show` / `sys_rman show`）。
- **不执行**：任何 DDL/DCL、参数修改、实例重启/关机、主备角色切换或节点重新加入、备份或恢复执行、连接终止、明文口令暴露。
- 所有查询均为非侵入式，不会改变目标实例的数据、配置或运行状态。

## 版本记录

- v1.0.0 | 2026-07-24 | 初始版本
