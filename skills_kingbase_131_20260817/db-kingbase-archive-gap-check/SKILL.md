---
name: db-kingbase-archive-gap-check
description: "Kingbase WAL 归档连续性（断档/间隙）核查技能。核心能力：通过 sys_stat_archiver 与归档目录核查已归档 WAL 段是否连续、是否存在缺失段、最近归档进度与失败计数，评估 PITR 恢复连续性。适用场景：PITR 可用性巡检、归档链路异常排查、备份连续性核对。禁用场景：不触发归档、不修改 archive_command、不删除/移动归档文件、不重启节点。"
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

> 负责 Kingbase WAL 归档连续性（断档/间隙）核查：仅查询、不触发归档、不修改 archive_command、不删移归档文件、不重启实例。

## 〇、Kingbase 配置与命名说明

> ⚠️ **命名差异**：归档统计视图为 `sys_stat_archiver`（PG 为 `pg_stat_archiver`），配置文件 `kingbase.conf`，WAL 段命名（`00000001 00000000 00000001`）与 PG 一致（默认 16MB）。Kingbase 常用 `sys_rman` 管理归档与备份，archive_command 多指向 sys_rman 或 cp。

| 用途 | Kingbase | PostgreSQL |
|-----|---------|-----------|
| 归档统计视图 | `sys_stat_archiver` | `pg_stat_archiver` |
| 当前 WAL LSN | `sys_current_wal_lsn()` | `pg_current_wal_lsn()` |
| 主配置文件 | `kingbase.conf` | `postgresql.conf` |
| 备份/归档工具 | `sys_rman` | `pg_basebackup`/`pg_rman` |

---

## 一、推理框架：归档连续性核查链

```
[开始] 获取目标实例连接(instance_host / port / db_name)
   │
   ▼
[步骤1] 归档配置确认
   │       archive_mode / archive_command / wal_level
   │       └─ archive_mode=on 且 wal_level>=replica 才具备归档能力
   ▼
[步骤2] 归档统计(sys_stat_archiver)
   │       archived_count / last_archived_wal / last_archived_time
   │       failed_count / last_failed_wal / last_failed_time
   ▼
[步骤3] 断档/间隙检测
   │       比对 last_archived_wal 序号与当前 WAL；
   │       扫描归档目录，确认段序列连续无空洞
   ▼
[步骤4] 时间线与保留窗口
   │       归档 WAL 的 timeline 与当前一致；
   │       归档保留覆盖 PITR 窗口(含基础备份)
   ▼
[步骤5] 风险判定
   │       failed_count 增长 / 段缺失 / 落后过多 → PITR 风险
   ▼
[结束] 输出归档连续性结论(不修改)
```

---

## 二、诊断步骤（全部只读）

### 步骤 1：归档配置确认

```sql
SELECT name, setting, unit
FROM sys_settings
WHERE name IN ('archive_mode', 'archive_command', 'wal_level', 'archive_timeout');
```

> `archive_mode` 应为 `on`；`wal_level` 须 ≥ `replica`（Kingbase 通常使用 `replica`）；`archive_command` 非空且可执行。

### 步骤 2：归档统计

```sql
SELECT archived_count,
       last_archived_wal,
       last_archived_time,
       failed_count,
       last_failed_wal,
       last_failed_time,
       stats_reset
FROM sys_stat_archiver;
```

> 关注：`failed_count` 是否持续增长；`last_archived_time` 是否长时间不更新（归档停滞）；`last_failed_wal` 指示首个失败段。

### 步骤 3：断档/间隙检测

```sql
-- 当前 WAL 位置（用于与 last_archived_wal 比较进度）
SELECT sys_current_wal_lsn() AS current_wal_lsn;

-- 计算已归档与当前之间的滞后段数（只读，逻辑估算）
SELECT sys_wal_lsn_diff(sys_current_wal_lsn(),
       sys_cast('0/0', 'pg_lsn') ) ;  -- 仅示意；实际以 last_archived_wal 解析为准
```

> **段序列连续性（归档目录扫描，只读）**：在归档目录（由 archive_command 决定，通常为 sys_rman 仓库或 cp 目标）列出 `0000000X*` 段文件，按 16 进制序号排序，确认相邻段号连续、无空洞；跨越 `.history` 文件时按时间线分段核对。本技能只"读目录列举"，不删移任何文件。

### 步骤 4：时间线与保留窗口

```sql
-- 当前时间线（用于核对归档 WAL 时间线一致）
SELECT timeline_id FROM sys_control_checkpoint();
```

> 归档 WAL 的 timeline（文件名前缀 `0000000X`）应与当前 `timeline_id` 匹配；时间线切换（如发生过 failover）后会生成新 `.history`，需确认历史段齐全。

### 步骤 5：风险判定表

| 信号 | 表现 | 风险 |
|------|------|------|
| 归档停滞 | `last_archived_time` 远超当前、failed_count 涨 | 高（PITR 断点） |
| 段缺失/空洞 | 归档目录序号不连续 | 高（无法连续恢复） |
| 时间线错配 | 归档段 timeline ≠ 当前 timeline 且无 history | 中-高 |
| 保留不足 | 归档段早于基础备份被清理 | 中（PITR 窗口不完整） |
| 归档连续且跟上 | archived 紧跟 current、failed=0 | 低 |

---

## 三、Kingbase 与 PostgreSQL 差异要点

1. **视图前缀**：归档统计用 `sys_stat_archiver`（PG 为 `pg_stat_archiver`），字段结构一致。
2. **WAL 段命名**：与 PG 完全相同（`00000001 00000000 00000001`，默认 16MB），断档检测逻辑通用。
3. **归档工具**：Kingbase 常用 `sys_rman` 做备份/归档管理，archive_command 多为 `sys_rman ...`；扫描归档目录时需注意 sys_rman 仓库的多级目录结构（与直接 cp 到扁平目录不同）。
4. **版本差异**：V8R6/V9 的 `sys_stat_archiver` 字段一致；`sys_control_checkpoint()` 的 `timeline_id` 两版本通用。

---

## 四、能力边界与关联技能

- **与 ha-status-query 的边界**：ha-status-query 仅概览级查看 `sys_stat_archiver`（failed_count 等）；本技能做**归档段序列级断档/间隙深度检测**，更细。
- **与 wal-manage 的边界**：wal-manage 关注 WAL 生成/保留/清理策略；本技能关注"已归档 WAL 是否连续可用（PITR 连续性）"。
- **与 backup-check / restore-test-check 的边界**：备份完整性/恢复演练交由二者；本技能提供恢复链路底层的归档连续性证据。
- **禁用**：不触发归档、不修改 archive_command/archive_mode、不删除/移动归档文件、不重启。

---

## 五、异常处理

- `archive_mode=off`：提示未开启归档，PITR 不可用，不报错。
- 归档目录不可列举：标记 unknown，建议人工确认 archive_command 目标权限。
- 版本列差异：缺失列标记 unknown 继续。
- 本技能为 `safe_level: query`，仅查询与只读目录列举。

---

## 六、安全边界（汇总）

- 仅允许：只读 SQL（sys_stat_archiver、sys_settings、sys_control_checkpoint()、sys_current_wal_lsn() 等）、归档目录**只读列举**（ls/find，不删移）。
- 禁用：触发归档、修改 archive_command/archive_mode/wal_level、删除/移动归档文件、重启实例、任何写操作。
