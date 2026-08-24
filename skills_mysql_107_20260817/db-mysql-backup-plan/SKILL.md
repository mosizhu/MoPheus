---
name: "db-mysql-backup-plan"
description: "MySQL备份执行方案技能（只读方案）。核心能力：根据备份类型生成XtraBackup物理备份或mysqldump逻辑备份的执行命令、前置检查、校验步骤与恢复演练建议。适用场景：需要生成标准备份执行方案（全量/增量物理备份、单库/单表逻辑备份、备份校验）时。禁用场景：不实际执行长耗时备份（xtrabackup --backup / mysqldump）、不实际恢复、不删除备份文件；仅生成命令与步骤，由运维按计划执行。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "backup_type"
    type: "string"
    required: true
    default: ""
    desc: "备份类型：full_xtrabackup/incremental_xtrabackup/mysqldump_full/mysqldump_schema（全量物理/增量物理/全量逻辑/单库单表逻辑）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 备份执行方案

> 根据备份类型生成 XtraBackup 物理备份或 mysqldump 逻辑备份的执行命令、前置检查、校验步骤与恢复演练建议。本技能为 query 级方案，不执行长耗时备份。自包含。

## 核心能力
- 单一职责：备份执行方案生成（命令 + 前置检查 + 校验步骤）。

## 适用场景
- 需要生成标准备份执行方案：全量/增量物理备份、单库/单表逻辑备份、备份校验。

## 禁用场景 / 安全边界
- 不实际执行长耗时备份（xtrabackup --backup / mysqldump）、不实际恢复、不删除备份文件。
- 仅生成命令与步骤，由运维按计划执行；单次生成耗时 ≤3s。

## 前置检查
```sql
-- 确认备份目录空间充足
SHOW VARIABLES LIKE 'datadir';
-- 确认 Binlog 开启（支持 PITR）
SHOW VARIABLES LIKE 'log_bin';
SHOW VARIABLES LIKE 'binlog_expire_logs_seconds';
-- 确认实例版本（XtraBackup 需匹配）
SELECT VERSION();
```

## 方案：XtraBackup 全量物理备份（命令，供执行）
```bash
# 全量备份
xtrabackup --backup --target-dir=/backup/full_$(date +%F) \
  --user=<bk_user> --password=<bk_pwd> --host=<host> --port=<port>

# 生成增量（基于上次全量/增量）
xtrabackup --backup --target-dir=/backup/inc_$(date +%F) \
  --incremental-basedir=/backup/full_YYYY-MM-DD \
  --user=<bk_user> --password=<bk_pwd>

# 准备（apply log，恢复前执行）
xtrabackup --prepare --target-dir=/backup/full_YYYY-MM-DD
# 若有增量：--prepare --apply-log-only 逐级，最后全量再 prepare 一次

# 校验
xtrabackup --verify --target-dir=/backup/full_YYYY-MM-DD
cat /backup/full_YYYY-MM-DD/xtrabackup_info
```

## 方案：mysqldump 逻辑备份（命令，供执行）
```bash
# 全库一致性备份（含触发/事件/ Routine）
mysqldump --single-transaction --routines --triggers --events \
  --master-data=2 --host=<host> --port=<port> -u<bk_user> -p<bk_pwd> \
  --all-databases > /backup/full_$(date +%F).sql

# 单库/单表
mysqldump --single-transaction --host=<host> -u<bk_user> -p<bk_pwd> <db_name> > /backup/<db_name>.sql
mysqldump --single-transaction --host=<host> -u<bk_user> -p<bk_pwd> <db_name> <tbl> > /backup/<db_name>_<tbl>.sql

# 校验
head -n 20 /backup/full_$(date +%F).sql | grep -E "MySQL dump|Server version"
tail -n 5 /backup/full_$(date +%F).sql | grep "Dump completed"
```

## 备份方案选择建议

| 场景 | 推荐方案 | 说明 |
|------|----------|------|
| 大库/需PITR/低恢复RTO | XtraBackup 全量+增量 | 物理备份，恢复快 |
| 小库/跨版本迁移/单库单表 | mysqldump | 逻辑备份，通用 |
| 需时间点恢复 | 物理/逻辑全备 + Binlog 归档 | Binlog 保留覆盖目标区间 |

## 恢复演练建议
- 恢复演练前确认备份完整性与 Binlog 连续性（见 restore-test-check）。
- 演练在低峰/隔离环境进行，校验数据一致性与业务可用性后再归档结论。

## 异常处理
- 本技能仅生成方案与校验步骤，不发起连接、不暴露原始报错栈。
