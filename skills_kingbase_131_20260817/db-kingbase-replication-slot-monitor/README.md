# Kingbase 复制槽监控

## 能力简介

`db-kingbase-replication-slot-monitor` 是一款 KingbaseES 复制槽运行监控技能，
用于预防复制槽堆积导致主库数据目录磁盘写满。技能通过只读查询系统视图，
监控全部复制槽的类型、活跃度与保留 WAL 量，识别失效槽（active=false 但仍保留 WAL），
评估是否即将触发 `max_slot_wal_keep_size` 限制，并输出槽健康度与分级风险预警。

技能定位为**只读诊断**，仅查询、不删除、不修改、不变更实例运行状态，安全等级 `query`。

## 适用场景

- 复制槽健康巡检：定期核对全部槽的 active / wal_status / retained_bytes。
- 磁盘水位预警：评估失效槽保留 WAL 是否会撑满数据目录。
- 失效槽清理前置评估：在清理动作执行前，量化失效槽的保留量与风险，给出处置建议。
- 备库滞后分析：通过 `sys_stat_replication` 定位物理槽 WAL 堆积的根因。


## 触发话术
- "检查复制槽健康状态"
- "复制槽堆积会不会撑满磁盘"
- "失效复制槽清理前置评估"
## 禁用场景

- 删除（清理）复制槽——本技能不执行任何删除动作。
- 修改复制槽配置或实例参数（如 `max_slot_wal_keep_size`）。
- 调整实例运行状态：变更运行状态、终止后端连接。
- 权限变更（赋权 / 撤权）。
- 自动执行修复——本技能只监控与预警，处置由数据 owner 在其他流程完成。

## 核心能力

1. **全量槽枚举**：读取 `sys_replication_slots`，列清每一个槽的 slot_type、active、
   wal_status、restart_lsn、confirmed_flush_lsn、retained_bytes。
2. **失效槽识别**：标记 `active = false` 且 `retained_bytes > 0` 的槽，作为磁盘风险主源。
3. **保留 WAL 量化**：汇总失效槽保留量并换算可读容量，对照数据目录磁盘水位。
4. **限制阈值评估**：读取 `sys_settings.max_slot_wal_keep_size`，对照
   wal_status（reserved / extended / unreserved / lost）给出逼近预警。
5. **备库滞后分析**：基于 `sys_stat_replication` 计算 replay_lag，定位堆积诱因。
6. **分级风险预警**：输出正常 / 关注 / 高危三级健康度，并给出处置建议（非本技能执行）。

推理框架：列出全量槽 → 标记失效槽 → 计算保留 WAL 与磁盘占用 → 对比限制阈值 → 风险预警。

## 入参说明

- **instance_host**（string，必填，默认空）
  Kingbase 实例地址，例如 `10.20.30.40` 或域名。监控连接的目标主机。
- **instance_port**（integer，选填，默认 54321）
  Kingbase 实例端口，未指定时使用 Kingbase 默认端口 54321。

> 连接需具备读取系统视图的只读权限；密码应通过连接提示或安全凭证文件传入，
> 本技能不在任何位置写入连接口令。

## 输出示例

以下为只读 ksql 示例命令（连接信息按需替换，口令不出现在命令中）：

```bash
ksql -h 10.20.30.40 -p 54321 -U monitor -d postgres -c \
"SELECT slot_name, slot_type, active, wal_status, retained_bytes,
        pg_size_pretty(retained_bytes) AS retained_pretty
   FROM sys_replication_slots
  ORDER BY retained_bytes DESC;"
```

示例输出（虚构但合理）：

```
           slot_name           | slot_type | active | wal_status | retained_bytes | retained_pretty
-------------------------------+-----------+--------+------------+----------------+-----------------
 logical_sub_orders            | logical   | f      | reserved   |    12884901888 | 12 GB
 physical_standby_node2        | physical  | t      | reserved   |     2147483648 | 2 GB
 logical_sub_inventory         | logical   | f      | extended   |     1073741824 | 1 GB
 physical_standby_node1        | physical  | t      | reserved   |      536870912 | 512 MB
(4 rows)
```

解读示例：
- `logical_sub_orders` 为失效槽（active=f），已保留 12 GB 且 wal_status=reserved，
  属高危，建议评估清理。
- `logical_sub_inventory` 为失效槽且 wal_status=extended，表示已超出
  max_slot_wal_keep_size 限制开始额外占用空间，需关注。
- 其余两个物理槽 active=t，处于正常复制状态。

## 安全边界

- 安全等级：`query`（仅查询）。
- 仅执行只读 SELECT 监控查询，访问 `sys_replication_slots`、`sys_stat_replication`、
  `sys_settings`、`sys_current_wal_lsn()` 等系统视图/函数。
- 不删除复制槽（不执行任何删除槽的操作）。
- 不修改槽配置与实例参数，不做参数写入式修改。
- 不变更实例运行状态，不终止后端连接。
- 不执行权限变更，不在命令或查询中写入连接口令。

## 版本记录

v1.0.0 | 2026-07-24 | 初始版本
