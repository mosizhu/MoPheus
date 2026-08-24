---
name: "db-kingbase-replication-slot-monitor"
description: "Kingbase复制槽运行监控技能。核心能力：监控sys_replication_slots全量槽的类型/活跃度/保留WAL量、识别失效槽(active=false仍保留WAL)、预警槽堆积导致磁盘写满风险、评估max_slot_wal_keep_size限制。适用场景：复制槽健康巡检、磁盘水位预警、失效槽清理前置评估。禁用场景：不删除复制槽、不修改槽配置、不调整参数。"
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

> 负责 Kingbase 复制槽监控：仅查询监控、不删除复制槽、不修改槽配置、不调整参数、不变更实例运行状态。

## 一、推理框架：复制槽健康诊断链

复制槽是主库保留 WAL 的"锚点"。一旦消费者（备库或逻辑订阅端）离线或滞后，
槽会持续保留 WAL，最终可能撑满数据目录磁盘。本技能的诊断推理按如下链路推进：

```
┌────────────────────────────────────────────────────────────────────┐
│                    复制槽健康诊断链（只读）                          │
└────────────────────────────────────────────────────────────────────┘

  STEP 1  列出全量槽
          └─ 查询 sys_replication_slots，取得每一个槽的
             slot_name / slot_type / active / wal_status / retained_bytes
                  │
  STEP 2  标记失效槽
          └─ 筛选 active = false 且 retained_bytes > 0 的槽
             （消费者已离线，但主库仍为其保留 WAL）
                  │
  STEP 3  计算保留 WAL 与磁盘占用
          └─ 汇总失效槽 retained_bytes，换算为可读容量
             对照数据目录磁盘水位，估算剩余可写空间
                  │
  STEP 4  对比限制阈值
          └─ 读取 sys_settings.max_slot_wal_keep_size
             比对 wal_status：'reserved' / 'extended' / 'unreserved' / 'lost'
                  │
  STEP 5  风险预警
          └─ 输出槽健康度（正常 / 关注 / 高危）
             对高危槽给出"建议评估清理"提示（由其他流程执行，本技能不执行）
```

推理原则：先看清全貌（STEP 1），再定位问题槽（STEP 2），量化影响（STEP 3），
对照限制（STEP 4），最后给出分级预警（STEP 5）。全程仅读取系统视图与函数，
不对实例做任何写操作。

## 二、诊断步骤

以下步骤均使用 Kingbase 系统视图与只读函数，所有 SQL 均为只读 SELECT。

### 步骤 1：列出全部复制槽

```sql
SELECT slot_name,
       slot_type,
       active,
       wal_status,
       restart_lsn,
       confirmed_flush_lsn,
       retained_bytes,
       pg_size_pretty(retained_bytes) AS retained_pretty
FROM sys_replication_slots
ORDER BY slot_name;
```

说明：slot_type 区分 'physical'（物理流复制）/ 'logical'（逻辑复制）；
active 表示消费者当前是否在线连接；retained_bytes 为槽已保留的 WAL 字节数。

### 步骤 2：标记失效槽（消费者离线但仍在保留 WAL）

```sql
SELECT slot_name,
       slot_type,
       active,
       wal_status,
       retained_bytes,
       pg_size_pretty(retained_bytes) AS retained_pretty
FROM sys_replication_slots
WHERE active = false
  AND retained_bytes > 0
ORDER BY retained_bytes DESC;
```

说明：active = false 且 retained_bytes > 0 即"失效槽"——这是磁盘写满风险的主要来源。
逻辑订阅端异常退出、备库长期停机均会产生此类槽。

### 步骤 3：计算保留 WAL 总量与磁盘水位

```sql
-- 实例级保留 WAL 概览（仅统计失效槽的保留量）
SELECT
  count(*) FILTER (WHERE active = false)                       AS inactive_slot_count,
  sum(retained_bytes) FILTER (WHERE active = false)            AS inactive_retained_bytes,
  pg_size_pretty(sum(retained_bytes) FILTER (WHERE active = false)) AS inactive_retained_pretty
FROM sys_replication_slots;

-- 数据目录路径（只读，用于对接 OS 磁盘水位核对）
SELECT setting AS data_directory
FROM sys_settings
WHERE name = 'data_directory';
```

说明：失效槽累计保留的 WAL 是评估磁盘风险的核心指标。数据目录剩余空间需通过
只读 OS 命令（如 `df -h <data_directory>`）在实例外部核对，本技能不执行任何写操作。

### 步骤 4：对比限制阈值 max_slot_wal_keep_size

```sql
-- 当前 WAL 写入位点
SELECT sys_current_wal_lsn() AS current_wal_lsn;

-- 处于 reserved 状态的槽及其保留量，对照实例限制
SELECT slot_name,
       slot_type,
       active,
       wal_status,
       retained_bytes,
       pg_size_pretty(retained_bytes) AS retained_pretty,
       (SELECT setting::bigint
          FROM sys_settings
         WHERE name = 'max_slot_wal_keep_size') AS max_slot_wal_keep_size
FROM sys_replication_slots
WHERE wal_status = 'reserved'
ORDER BY retained_bytes DESC;
```

说明：max_slot_wal_keep_size 为 0 表示不限制（风险最高）；非 0 时，
当保留量逼近该值，wal_status 会由 'reserved' 转为 'extended' 直至 'unreserved'/'lost'，
逻辑槽可能丢失数据。本技能仅展示该对照关系，不修改该参数。

### 步骤 5：评估备库滞后（堆积诱因）

```sql
SELECT application_name,
       state,
       sync_state,
       pg_current_wal_lsn() - replay_lsn AS replay_lag_bytes,
       pg_size_pretty(pg_current_wal_lsn() - replay_lsn) AS replay_lag_pretty
FROM sys_stat_replication
ORDER BY application_name;
```

说明：replay_lag_bytes 越大，物理备库追赶越慢，对应物理槽的 WAL 保留越久。
该查询用于定位"堆积"的根因是否来自备库滞后。

## 三、输出解读

基于上述查询，对单个复制槽给出健康度分级与风险阈值：

- **正常（健康）**
  - active = true，wal_status = 'reserved'，retained_bytes 稳定或随消费推进回落。
  - 物理槽 replay_lag 处于可接受范围（由业务定义，通常 < 数百 MB）。

- **关注（需留意）**
  - active = false 但 retained_bytes 较小（例如 < 1 GB），且预计短期内恢复消费者。
  - wal_status = 'extended'（已超过 max_slot_wal_keep_size，开始额外占用空间但仍可用）。

- **高危（必须预警）**
  - active = false 且 retained_bytes 持续增长（例如 > 数 GB 并逐日上升）——典型失效槽。
  - wal_status = 'reserved' 且 retained_bytes 逼近 max_slot_wal_keep_size（未限制时为 0，尤为危险）。
  - wal_status = 'unreserved' 或 'lost'（逻辑槽已可能丢数据）。
  - 失效槽累计保留量占数据目录剩余空间比例过高（结合 OS 磁盘水位判断）。

典型预警话术示例：
「槽 logical_sub_orders 已失效（active=false），当前保留 WAL 12 GB 且持续增长，
wal_status=reserved，已逼近 max_slot_wal_keep_size 限制；建议评估清理该失效槽。
（清理动作由数据 owner 在其他流程执行，本技能仅做监控与预警。）」

## 四、安全边界

- 本技能 `safe_level: query`，**仅执行只读查询监控**。
- 所有 SQL 均为 SELECT 形式，只读访问 `sys_replication_slots`、`sys_stat_replication`、
  `sys_settings` 及 `sys_current_wal_lsn()` 等系统视图/函数，不产生任何写副作用。
- 明确禁用的场景（本技能绝不执行）：
  - 不删除复制槽（不执行任何删除槽的操作）。
  - 不修改槽配置（不调整 `max_slot_wal_keep_size` 等参数，不做参数写入式修改）。
  - 不调整实例参数、不变更实例运行状态。
  - 不执行权限变更（不含赋权、撤权等操作）。
  - 不终止后端连接。
  - 不在任何查询或连接中写入连接口令。
