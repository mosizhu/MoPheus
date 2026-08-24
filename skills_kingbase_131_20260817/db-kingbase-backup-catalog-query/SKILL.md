---
name: "db-kingbase-backup-catalog-query"
description: "Kingbase物理备份目录(sys_rman)状态查询技能。核心能力：查询sys_rman备份目录中最新全量/增量/归档备份链、备份大小与有效性、PITR可恢复窗口、保留策略合规。适用场景：备份完整性巡检、PITR可恢复窗口评估、备份保留合规核查。禁用场景：不执行实际备份/恢复、不删除备份文件、不修改备份配置。"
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
  - name: "backup_target"
    type: "string"
    required: false
    default: ""
    desc: "sys_rman 备份目标目录（如 /backup/kingbase），默认从 sys_rman.ini 读取"
  - name: "config_path"
    type: "string"
    required: false
    default: ""
    desc: "sys_rman.ini 配置文件路径（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# db-kingbase-backup-catalog-query

## 一、推理框架

```text
[用户请求]
    |
    +-- 查询备份目录? --> 执行 sys_rman show（只读列出备份链）
    +-- 校验备份有效性? --> 执行 sys_rman validate
    +-- 评估PITR窗口? --> 取最新全备LSN ~ 当前WAL LSN + 归档连续性
    +-- 保留策略合规? --> 比对备份链数量与 retention 配置
    +-- 修改备份配置/执行备份? --> 超出范围，仅输出查询
    +-- 其他? --> 匹配SQL/命令章节
```

决策逻辑说明：
- sys_rman 是 Kingbase 物理备份工具（类 pg_rman），备份目录含全量/增量/归档及元数据
- 备份完整性需 TRAIN(show) + 校验(validate) 双重确认；PITR 可行性依赖 WAL 归档连续性
- 本技能所有操作均为只读：sys_rman show / validate 不修改备份，SQL 侧仅查询系统视图

## 二、sys_rman 备份目录查询（只读 CLI）

```bash
# 1) 列出备份目录中的备份链（只读，不修改）
sys_rman -c ${config_path:-/backup/kingbase/sys_rman.ini} show

# 2) 校验最新备份与归档的有效性（只读检查）
sys_rman -c ${config_path:-/backup/kingbase/sys_rman.ini} validate

# 3) 若使用 catalog 模式（V9 支持将元数据写入 catalog 库），查询 catalog：
#    sys_rman -c sys_rman.ini --catalog=host:port:db:user:pass show
```

## 三、PITR 可恢复窗口评估（SQL 侧）

```sql
-- 当前 WAL 位置（PITR 时间窗上界）
SELECT sys_current_wal_lsn() AS current_lsn,
       sys_walfile_name(sys_current_wal_lsn()) AS current_wal_file;

-- 归档状态（确认 WAL 连续可追，时间窗下界由最新全备决定）
SELECT archived_count, failed_count,
       last_archived_wal, last_archived_time,
       last_failed_wal, last_failed_time
FROM sys_stat_archiver;

-- 复制槽保留的 WAL（防止备份/PITR 所需 WAL 被回收）
SELECT slot_name, active, restart_lsn,
       sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS wal_keep_bytes
FROM sys_replication_slots;

-- 归档配置（PITR 前提）
SHOW archive_mode;
SHOW archive_command;
```

## 四、备份目标可用性检查（只读）

```sql
-- 备份保留相关参数（评估保留窗口下限）
SHOW wal_keep_size;
SHOW max_slot_wal_keep_size;

-- 数据库大小（评估全量备份窗口与备份目标容量需求）
SELECT datname,
       sys_size_pretty(sys_database_size(datname)) AS db_size
FROM sys_database
WHERE datallowconn = true
ORDER BY sys_database_size(datname) DESC;
```

```bash
# 备份目标目录可读性与剩余空间（OS 层只读检查）
df -h ${backup_target:-/backup/kingbase}
ls -lh ${backup_target:-/backup/kingbase}
```

## 五、版本兼容性说明（V8R6 vs V9）

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_rman 物理备份 | 支持 | 支持 | 类 pg_rman |
| sys_rman show / validate | 支持 | 支持 | 只读列出/校验 |
| catalog 模式 | 部分 | 支持 | V9 可将元数据写入 catalog 库 |
| 归档连续性依赖 sys_stat_archiver | 支持 | 支持 | PITR 前提一致 |

**适配策略**：
- V8R6 多为文件式备份目录（history 文件 + sys_rman.ini），`sys_rman show` 读取之
- V9 支持 catalog 模式，元数据可查 catalog 库；无 catalog 时回退文件式
- PITR 可行性以 archive_mode=on + 归档连续 + 基础备份存在为前提

## 六、能力边界与关联技能定位

### 本技能定位
Kingbase 物理备份目录(sys_rman)专项查询技能。负责只读列出备份链、校验有效性、评估 PITR 可恢复窗口与保留合规。

### 与关联技能的边界划分
- 与 backup-check：backup-check 关注备份文件与 PITR 可行性评估，本技能聚焦 sys_rman 备份目录与可恢复窗口计算
- 与 restore-test-check：恢复演练由该技能负责，本技能仅查询目录不演练
- 与 backup-plan：备份策略规划由其负责，本技能仅巡检现状

## 七、推理总结

本技能聚焦 Kingbase 物理备份目录查询。核心覆盖维度：
- 备份链：sys_rman show 列出全量/增量/归档
- 有效性：sys_rman validate 校验
- PITR 窗口：最新全备 LSN ~ 当前 WAL LSN + 归档连续性
- 保留合规：备份链数量 vs retention 配置
- 目标可用：备份目录空间与可读性

本技能严格为"查询"定位能力：
- 不执行实际备份/恢复、不删除备份文件、不修改备份配置
- 备份执行与恢复演练由 DBA 按 backup-plan / restore-test-check 流程进行
