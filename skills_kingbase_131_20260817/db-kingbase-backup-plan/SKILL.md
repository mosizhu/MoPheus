---
name: "db-kingbase-backup-plan"
description: "Kingbase备份执行方案生成技能。生成sys_basebackup物理备份或sys_dump逻辑备份的执行命令、前置检查、校验步骤与恢复演练建议。适用场景：需要生成标准备份执行方案（全量/增量物理备份、单库/单表逻辑备份）；备份策略设计与备份周期规划；灾备演练前备份方案准备。禁用场景：不实际执行长耗时备份（sys_basebackup/sys_dump）；不实际恢复、不删除备份文件；仅生成命令与步骤，由运维按计划执行"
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

# Kingbase 备份执行方案

## 核心能力

根据备份类型（全量/增量/差异）生成sys_basebackup物理备份或sys_dump逻辑备份的执行方案，包含前置检查、备份命令、校验步骤与恢复演练建议。

## 适用场景

- 需要生成标准备份执行方案（全量/增量物理备份、单库/单表逻辑备份）
- 备份策略设计与备份周期规划
- 灾备演练前备份方案准备

## 禁用场景

- 不实际执行长耗时备份（sys_basebackup/sys_dump）
- 不实际恢复、不删除备份文件
- 仅生成命令与步骤，由运维按计划执行

## 备份方案参考

### 1. 物理备份（sys_basebackup）

```sql
-- 前置检查
SELECT pg_is_in_recovery();  -- 确认是否为主库
SELECT * FROM sys_stat_replication;  -- 检查复制状态
SHOW wal_level;  -- 确认wal_level >= replica
SHOW max_wal_senders;  -- 确认 >= 1

-- 全量物理备份命令（在备库或专用复制账号执行）
-- sys_basebackup -D /backup/base -Ft -z -P -U replication -h primary_host -p 54321
-- -Ft: tar格式  -z: gzip压缩  -P: 显示进度

-- 增量备份（基于基础备份）
-- sys_basebackup -D /backup/incr -Ft -z -P -U replication -h primary_host -p 54321 -c fast
```

### 2. 逻辑备份（sys_dump）

```sql
-- 单库逻辑备份
-- sys_dump -U sysdba -h localhost -p 54321 -F c -f /backup/mydb.dump mydb

-- 单表逻辑备份
-- sys_dump -U sysdba -h localhost -p 54321 -F c -t public.orders -f /backup/orders.dump mydb

-- 仅Schema备份
-- sys_dump -U sysdba -h localhost -p 54321 -F c -s -f /backup/schema.dump mydb

-- 仅数据备份
-- sys_dump -U sysdba -h localhost -p 54321 -F c -a -f /backup/data.dump mydb
```

### 3. 归档日志备份

```sql
-- 检查归档配置
SHOW archive_mode;
SHOW archive_command;
SHOW archive_timeout;

-- 查看归档状态
SELECT * FROM sys_stat_archiver;

-- 归档文件位置检查
-- ls -la $KINGBASE_DATA/pg_wal/archive_status/
```

## 备份策略建议

| 备份类型 | 频率 | 保留周期 | 适用场景 |
|---------|------|---------|---------|
| 全量物理备份 | 每周 | 4周 | 周期性基准备份 |
| 增量物理备份 | 每日 | 7天 | 日常增量备份 |
| 逻辑备份(全库) | 每日 | 14天 | 数据迁移/快速恢复 |
| 归档日志 | 实时 | 30天 | PITR恢复 |
| Schema备份 | 变更前 | 90天 | DDL回滚 |

## 备份校验

```sql
-- 校验备份文件完整性
-- sys_restore -l /backup/mydb.dump  -- 列出备份内容
-- sys_restore -c /backup/mydb.dump  -- 校验备份

-- 恢复演练（在新实例上）
-- sys_restore -U sysdba -d test_db -F c /backup/mydb.dump
```

## 输出格式

方案应包含：备份类型选择依据、前置检查清单、执行命令、校验步骤、恢复演练建议、保留策略。
