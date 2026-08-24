---
name: "db-kingbase-backup-restore-plan"
description: "Kingbase备份恢复完整方案技能。生成物理备份+逻辑备份+归档日志的完整备份策略与恢复序列，包含PITR方案。适用场景：备份策略设计；灾备方案规划；恢复方案生成。禁用场景：不执行备份/恢复操作；不删除备份文件；不修改备份配置"
version: "v1.0.0"
tags:
  - "db-ops"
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
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "数据库名称（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 备份恢复完整方案

## 核心能力

生成物理备份（sys_basebackup）+逻辑备份（sys_dump）+归档日志的完整备份策略，包含备份调度、保留策略、恢复序列、PITR步骤的完整方案。

## 适用场景

- 备份策略设计
- 灾备方案规划
- 恢复方案生成
- 灾备演练准备

## 禁用场景

- 不执行备份/恢复操作
- 不删除备份文件
- 不修改备份配置

## 备份策略框架

### 1. 物理备份策略

```sql
-- 前置检查
SHOW wal_level;           -- 必须 >= replica
SHOW archive_mode;        -- 必须为 on/always
SHOW archive_command;     -- 归档命令配置
SHOW max_wal_senders;     -- >= 1
SELECT * FROM sys_stat_archiver;  -- 归档状态

-- 全量物理备份（每周日02:00）
-- sys_basebackup -D /backup/full_$(date +%Y%m%d) -Ft -z -P -U replication -h primary -p 54321

-- 增量备份（基于WAL归档，每日02:00）
-- 无需额外命令，WAL归档即为增量
```

### 2. 逻辑备份策略

```sql
-- 全库逻辑备份（每日03:00）
-- sys_dump -U sysdba -F c -f /backup/logical/mydb_$(date +%Y%m%d).dump mydb

-- 关键表逻辑备份（每日04:00，高频变更表）
-- sys_dump -U sysdba -F c -t public.orders -t public.users -f /backup/logical/critical_$(date +%Y%m%d).dump mydb

-- Schema备份（变更前触发）
-- sys_dump -U sysdba -s -f /backup/schema/schema_$(date +%Y%m%d%H%M).dump mydb
```

### 3. 归档日志策略

```sql
-- 归档配置
-- archive_mode = on
-- archive_command = 'test ! -f /archive/%f && cp %p /archive/%f'
-- archive_timeout = 300  -- 5分钟强制切换

-- 检查归档状态
SELECT archived_count, failed_count,
       last_archived_wal, last_archived_time,
       last_failed_wal, last_failed_time
FROM sys_stat_archiver;
```

## 恢复方案

### 1. PITR时间点恢复

```bash
# 步骤1: 停止Kingbase
# sys_ctl stop -D $KINGBASE_DATA

# 步骤2: 恢复最近的全量物理备份
# rm -rf $KINGBASE_DATA/*
# tar -xzf /backup/full_20260810/base.tar.gz -C $KINGBASE_DATA/

# 步骤3: 配置恢复参数
# cat >> $KINGBASE_DATA/kingbase.auto.conf << EOF
# restore_command = 'cp /archive/%f %p'
# recovery_target_time = '2026-08-15 10:30:00'
# recovery_target_action = 'promote'
# EOF

# 步骤4: 创建recovery.signal
# touch $KINGBASE_DATA/recovery.signal

# 步骤5: 启动Kingbase（自动开始恢复）
# sys_ctl start -D $KINGBASE_DATA

# 步骤6: 验证恢复
# psql -c "SELECT pg_is_in_recovery();"
# psql -c "SELECT now();"
```

### 2. 逻辑备份恢复

```bash
-- 恢复整个数据库
-- sys_restore -U sysdba -d mydb -F c -c /backup/logical/mydb_20260815.dump

-- 恢复单表
-- sys_restore -U sysdba -d mydb -F c -t public.orders /backup/logical/critical_20260815.dump

-- 仅恢复数据（不创建对象）
-- sys_restore -U sysdba -d mydb -F c -a -t public.orders /backup/logical/critical_20260815.dump
```

### 3. 跨实例恢复

```bash
-- 恢复到新实例
-- 1. 创建新实例: initdb -D /new_data
-- 2. 启动新实例: sys_ctl start -D /new_data
-- 3. 创建数据库: createdb -p 54322 mydb_restored
-- 4. 恢复: sys_restore -p 54322 -U sysdba -d mydb_restored -F c /backup/logical/mydb_20260815.dump
-- 5. 验证: psql -p 54322 -d mydb_restored -c "SELECT count(*) FROM orders;"
```

## 保留策略

| 备份类型 | 频率 | 保留周期 | 存储位置 |
|---------|------|---------|---------|
| 全量物理备份 | 每周日 | 4周 | 本地+异地 |
| WAL归档 | 实时 | 30天 | 本地+异地 |
| 全库逻辑备份 | 每日 | 14天 | 本地 |
| 关键表逻辑备份 | 每日 | 7天 | 本地 |
| Schema备份 | 变更前 | 90天 | 版本控制 |

## 恢复验证清单

| 验证项 | 方法 | 通过标准 |
|--------|------|---------|
| 备份文件完整性 | sys_restore -l | 列出内容无误 |
| 恢复后启动 | sys_ctl start | 正常启动无错误 |
| 数据一致性 | 行数比对 | 与源库一致 |
| 关键业务表 | SELECT count(*) | 数据完整 |
| 索引完整性 | REINDEX CHECK | 无损坏 |
| 日志检查 | 查看kingbase.log | 无ERROR |
