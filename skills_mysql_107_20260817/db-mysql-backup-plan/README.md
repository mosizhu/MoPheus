# MySQL 备份执行方案

## 能力简介
本技能根据备份类型生成 XtraBackup 物理备份或 mysqldump 逻辑备份的执行命令、前置检查、校验步骤与恢复演练建议。本技能为只读方案（query 级），不执行长耗时备份。自包含、单一职责。

## 适用场景
- 生成标准备份执行方案：全量/增量物理备份、单库/单表逻辑备份、备份校验

## 触发话术
- "给我一套 XtraBackup 全量备份的执行方案"
- "生成 mysqldump 单库备份命令"
- "备份前要做哪些前置检查和校验"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| backup_type | string | 是 | | 备份类型：full_xtrabackup/incremental_xtrabackup/mysqldump_full/mysqldump_schema |

## 输出示例
```
备份类型: full_xtrabackup
━━━━━━━━━━━━━━━━━
前置检查:
  - datadir 与备份目录空间确认
  - log_bin=ON, binlog_expire_logs_seconds 确认
执行命令:
  xtrabackup --backup --target-dir=/backup/full_2026-07-24 ...
校验:
  xtrabackup --verify --target-dir=...
  cat xtrabackup_info
注意: 以上仅为方案命令，不实际执行长耗时备份
```

## 安全边界
- 本技能安全等级为 query（tags: db-ops），仅生成命令与步骤。
- 不实际执行备份、不实际恢复、不删除备份文件。

## 禁用场景
- 不实际执行长耗时备份（xtrabackup --backup / mysqldump）
- 不实际恢复操作
- 不删除备份文件

## 版本记录
- v1.0.0（2026-07-24）：新建。按出厂标准化落地，单一职责「备份执行方案」（query/db-ops），生成 XtraBackup/mysqldump 命令+校验步骤，不执行长耗时备份。
