---
name: "db-kingbase-clone-execute"
description: "Kingbase物理备份与克隆预检技能。核心能力：sys_basebackup前置条件检查、物理备份方案选型评估、备份进度监控、备份后一致性验证、流复制节点初始化评估、复制槽创建指导。适用场景：评估物理备份可行性、查询备份进度、验证备份结果、流复制新节点恢复方案评估。禁用场景：不直接执行sys_basebackup命令、不创建/删除复制槽、不修改任何参数配置。本技能提供复制槽创建与配置指导。"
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
  - name: "donor_host"
    type: "string"
    required: false
    default: ""
    desc: "捐赠方（源）实例地址（可选，用于双端兼容性检查）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 物理备份与克隆预检技能

## 〇、Kingbase配置文件命名说明

> ⚠️ **重要**: Kingbase的配置文件命名与PostgreSQL不同，请严格区分！

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件(ALTER SYSTEM) | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |
| 认证配置文件 | `sys_hba.conf` | ~~`pg_hba.conf`~~ |
| 标识文件 | `kingbase.pid` | ~~`postmaster.pid`~~ |

```sql
-- 查询Kingbase数据目录（kingbase.conf所在位置）
SELECT name, setting FROM sys_settings WHERE name = 'data_directory';

-- 查询kingbase.auto.conf文件位置
SELECT name, setting FROM sys_settings
WHERE name IN ('data_directory', 'config_file', 'hba_file', 'ident_file');
```

> 注意: 所有ALTER SYSTEM修改的参数存储在`kingbase.auto.conf`中,需执行`SELECT sys_reload_conf();`重新加载。


> 本技能以查询评估为主，覆盖物理备份前置检查、备份方案评估、流复制节点初始化评估、备份后一致性验证。所有操作均为只读查询，不执行任何配置变更、不创建/删除复制槽、不直接调用 sys_basebackup。


## 一、预检推理链

```
用户计划执行物理备份或初始化流复制节点
    |
    v
[步骤1] 版本与平台一致性检查 → 双方版本是否兼容
    | 不兼容 → 预检不通过，建议评估版本差异影响
    v
[步骤2] 归档模式检查 → archive_mode 是否为 on
    | 未开启 → 预检告警，物理备份需依赖WAL归档保证一致性
    v
[步骤3] 复制槽与连接数检查 → 是否有足够资源创建复制槽
    | 不足 → 预检告警，建议DBA评估调整 max_replication_slots / max_wal_senders
    v
[步骤4] 磁盘空间余量 → 剩余空间是否 >= 数据量 x 1.5
    | 不足 → 预检不通过，需扩容
    v
[步骤5] WAL归档连续性检查 → sys_stat_archiver 状态是否正常
    | 异常 → 预检告警，需修复归档失败
    v
[步骤6] 当前活跃事务检查 → 是否处于低峰期
    | 活跃事务过多 → 预检告警，建议低峰期执行
    v
[步骤7] 生成预检报告（通过/不通过 + 风险清单 + 操作建议）
```

决策逻辑说明：
- 本技能仅执行查询评估，所有建议输出给DBA人工决策
- 不执行任何写操作、不修改配置、不创建/删除复制槽
- 实际物理备份操作需由DBA在独立变更窗口执行

---

## 二、版本与平台一致性检查

```sql
-- 检查实例版本
SELECT version();

-- 检查数据库系统标识符（同一集群应一致，跨集群不同）
SELECT system_identifier FROM sys_control_system();

-- 查看编译平台信息
SHOW server_version;
SHOW server_encoding;
SHOW lc_collate;
```

---

## 三、归档模式与WAL配置检查

```sql
-- 检查WAL级别（物理备份要求 replica 或更高）
SHOW wal_level;

-- 检查归档模式
SHOW archive_mode;

-- 检查归档命令配置
SHOW archive_command;

-- 检查WAL归档状态
SELECT archived_count, failed_count, last_archived_wal, last_archived_time,
       last_failed_wal, last_failed_time, stats_reset
FROM sys_stat_archiver;

-- 检查当前WAL位置
SELECT sys_current_wal_lsn(), sys_walfile_name(sys_current_wal_lsn());
```

---

## 四、磁盘空间余量估算

```sql
-- 估算业务数据量（GB）
SELECT
    ROUND(SUM(sys_database_size(datname)) / 1024.0 / 1024.0 / 1024.0, 2) AS total_size_gb
FROM sys_database WHERE datallowconn;

-- 查看表空间占用
SELECT spcname,
       sys_size_pretty(sys_tablespace_size(oid)) AS size
FROM sys_tablespace WHERE spcname !~ '^sys_';

-- 单个数据库大小
SELECT datname, sys_size_pretty(sys_database_size(datname)) AS size
FROM sys_database WHERE datallowconn ORDER BY sys_database_size(datname) DESC;
```

---

## 五、复制槽与连接资源检查

```sql
-- 查看当前WAL发送进程使用
SELECT * FROM sys_stat_replication;

-- 查看复制槽使用情况
SELECT slot_name, slot_type, active, restart_lsn, confirmed_flush_lsn,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS wal_lag_bytes
FROM sys_replication_slots;

-- 查看max_wal_senders与已用数量
SHOW max_wal_senders;
SELECT count(*) AS used_wal_senders FROM sys_stat_replication;

-- 查看max_replication_slots与已用数量
SHOW max_replication_slots;
SELECT count(*) AS used_slots FROM sys_replication_slots;

-- 评估建议：如复制槽不足，建议DBA评估后调整
-- ALTER SYSTEM SET max_replication_slots = <N>;
-- ALTER SYSTEM SET max_wal_senders = <N>;
-- 需重启实例生效
```

---

## 五、复制槽管理指导（V8R6 & V9 均支持）

> ✅ **重要澄清**: Kingbase V8R6 和 V9 均**完全支持**复制槽功能！包括物理复制槽和逻辑复制槽。

### 5.1 复制槽功能版本支持

| 版本 | 物理复制槽 | 逻辑复制槽 | 说明 |
|-----|----------|----------|------|
| V8R6 | ✅ 支持 | ✅ 支持 | 完整支持流复制备库激活复制槽 |
| V9 | ✅ 支持 | ✅ 支持 | 增强了复制槽管理功能 |

### 5.2 sys_basebackup + 复制槽的标准流程

```bash
# 标准物理备份+创建复制槽的流程（需由DBA在维护窗口执行）
# 1. 在主库创建专用复制槽
ksql -h <主库IP> -p 54321 -U system -d test <<EOF
SELECT sys_create_physical_replication_slot('standby_slot_01');
EOF

# 2. 执行物理备份，并通过流复制协议指定复制槽
sys_basebackup -h <主库IP> -p 54321 -U replication_user \
    -D /data/standby01 \
    -Xs -P -v \
    -S standby_slot_01 \
    -R  # -R参数自动生成standby.signal和kingbase.auto.conf配置
```

### 5.3 备库激活复制槽的关键配置

在备库的 `kingbase.auto.conf` 中（`sys_basebackup -R` 自动生成）：

```ini
# kingbase.auto.conf - 备库自动生成的关键配置
primary_conninfo = 'user=replication_user password=<密码> host=<主库IP> port=54321 application_name=standby01'
primary_slot_name = 'standby_slot_01'  # 关键：激活复制槽
restore_command = ''  # WAL恢复命令（如有归档）
```

### 5.4 复制槽状态评估查询

```sql
-- 评估1：复制槽资源是否充足
SHOW max_replication_slots;  -- 当前上限
SELECT count(*) AS used_slots FROM sys_replication_slots;  -- 已使用数量

-- 评估2：复制槽健康状态
SELECT slot_name,
       slot_type,
       plugin,
       database,
       active,
       restart_lsn,
       confirmed_flush_lsn,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS restart_lag_bytes,
       sys_size_pretty(sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn)) AS restart_lag_size
FROM sys_replication_slots;

-- 评估3：检查复制槽是否被备库正确使用
SELECT s.slot_name, s.active,
       r.client_addr AS standby_ip,
       r.application_name AS standby_name,
       r.state AS replication_state,
       sys_wal_lsn_diff(sys_current_wal_lsn(), s.restart_lsn) AS lag_bytes
FROM sys_replication_slots s
LEFT JOIN sys_stat_replication r ON s.slot_name = r.application_name;
```

### 5.5 复制槽不足时的扩缩容建议

```sql
-- 如复制槽不足，建议DBA评估后调整（需重启实例生效）
-- 评估当前需求
SELECT slot_name, restart_lsn, active FROM sys_replication_slots;

-- 提供方案（不直接执行）：
-- ALTER SYSTEM SET max_replication_slots = <新值>;
-- SELECT sys_reload_conf();
-- 注意：需重启实例生效
```

### 5.6 备库激活复制槽的常见问题排查

| 问题现象 | 可能原因 | 排查方向 |
|---------|---------|---------|
| 复制槽 `active = false` | 备库未连接或配置错误 | 检查`primary_slot_name`配置、备库网络连通性 |
| WAL无限堆积 | 复制槽未消费但未删除 | 清理inactive复制槽或修复备库连接 |
| 备库无法启动 | 复制槽名称不匹配 | 确认`primary_slot_name`与主库slot_name一致 |
| 复制槽inactive时间过长 | 备库长时间未启动 | 评估WAL保留策略`max_slot_wal_keep_size` |

## 六、活跃事务与锁检查

```sql
-- 检查活跃事务数量
SELECT count(*) AS active_transactions
FROM sys_stat_activity
WHERE state = 'active' AND xact_start IS NOT NULL;

-- 检查长事务（超过5分钟）
SELECT pid, usename, datname, state,
       left(query, 100) AS query_preview,
       ROUND(EXTRACT(EPOCH FROM (now() - xact_start))) AS xact_duration_sec
FROM sys_stat_activity
WHERE xact_start IS NOT NULL
  AND now() - xact_start > interval '5 minutes'
ORDER BY xact_start;

-- 检查当前锁等待情况
SELECT * FROM sys_locks WHERE NOT granted;
```

---

## 七、备份后一致性验证查询

```sql
-- 验证备份集中的数据完整性（需在备份恢复后的实例上执行）
-- 1. 系统表完整性检查
SELECT count(*) AS system_tables FROM sys_class WHERE relkind = 'r' AND relnamespace = 'sys_catalog'::regnamespace;

-- 2. 用户表数量核对
SELECT count(*) AS user_tables FROM sys_class WHERE relkind = 'r' AND relnamespace NOT IN ('sys_catalog'::regnamespace, 'information_schema'::regnamespace);

-- 3. 数据库对象统计
SELECT relkind, count(*) AS cnt
FROM sys_class
WHERE relnamespace NOT IN ('sys_catalog'::regnamespace, 'information_schema'::regnamespace)
GROUP BY relkind ORDER BY relkind;

-- 4. 检查WAL一致性（备库恢复模式下）
SELECT sys_is_in_recovery() AS in_recovery,
       sys_last_xact_replay_timestamp() AS last_replay_time,
       sys_current_wal_lsn() AS current_lsn;
```

---

## 八、预检报告模板

```
=== Kingbase物理备份前置预检报告 ===
【基本信息】
- 源实例地址：<donor_host>:<port>
- 目标实例地址：<recipient_host>:<port>（如适用）
- 预检时间：<timestamp>

【检查项明细】
1. 版本一致性：Donor vX / Recipient vY  [通过/不通过]
2. 归档模式：archive_mode = on / off  [通过/不通过]
3. WAL级别：wal_level = replica / minimal  [通过/不通过]
4. 磁盘空间：数据量 A GB，建议 >= A*1.5 GB  [通过/不通过]
5. 复制槽资源：已用 N / 上限 M  [通过/告警]
   - 建议：如不足，DBA可调整 max_replication_slots（需重启）
6. WAL归档状态：archived_count = X, failed_count = Y  [通过/告警]
7. 活跃事务：N 个（建议 < 5）  [通过/告警]

【操作建议】
- 如全部通过：可在业务低峰期由DBA执行 sys_basebackup
- 如存在告警项：建议先处理告警项，再执行备份
- 如存在不通过项：不建议执行备份，需先修复问题

【风险提示】
- 物理备份会消耗IO和网络资源，建议在业务低峰期执行
- 备份期间WAL会持续增长，请确保磁盘空间充足
- 复制槽创建/删除属于变更操作，需走变更流程
```

---

## 九、异常处理与边界

- 本技能所有查询在统一入口封装异常捕获，捕获连接/权限/语法异常后返回结构化错误（错误码+中文说明），不对外暴露原始堆栈（stack trace）。
- 连接失败：返回 `{status:error, code:CONN_FAIL, message:"无法连接实例，请检查地址/端口/账号"}`。
- 权限不足：返回 `{status:error, code:PERM_DENY, message:"当前账号缺少查询权限，物理备份相关操作需REPLICATION权限"}`。
- 复制槽已满：返回 `{status:warning, code:SLOT_FULL, message:"复制槽已达上限，建议DBA评估后清理无用槽或调整max_replication_slots"}`。
- 其余异常：返回 `{status:error, code:UNKNOWN, message:"查询执行异常，请联系DBA"}`，原始异常仅在内部日志留痕。
- 本技能**安全等级为 query，仅执行只读查询评估**。实际备份、复制槽管理、参数调整等变更操作需由DBA在独立变更流程中人工执行。

> **适用场景**: 物理备份可行性评估、流复制新节点初始化前置检查、备份条件自查、备份后一致性验证
