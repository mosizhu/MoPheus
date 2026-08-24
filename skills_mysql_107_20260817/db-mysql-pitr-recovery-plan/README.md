# MySQL 时间点恢复（PITR）执行方案生成 说明文档

## 能力简介
基于全量备份（XtraBackup 物理备份或 mysqldump 逻辑备份）+ Binlog 回放，生成将实例恢复到指定时间点（Point-In-Time Recovery）的标准化执行 runbook，包含「准备全量备份 -> 还原 -> mysqlbinlog 按 --stop-datetime 提取并应用」的完整命令序列，以及目标时间选取要点、恢复验证与回退说明。轻量化、通用化、自包含，仅产出方案与命令，不直接执行。PITR 可行性校验由 db-mysql-restore-test-check 负责。

## 适用场景
- 将实例恢复到某误操作（误删/误改/数据损坏）发生前的精确时间点。
- 生成 PITR 执行命令序列（物理或逻辑备份 + Binlog）。
- 规划全量备份加 Binlog 的定点恢复演练或真实恢复。

## 触发话术
- "生成 MySQL 时间点恢复（PITR）的执行命令"
- "帮我把库恢复到今天上午 10 点误删之前"
- "全量备份加 Binlog 怎么恢复到指定时间"
- "XtraBackup 备份怎么配合 binlog 做定点恢复"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 待恢复实例地址（host:port） |
| backup_type | string | 否 | xtrabackup | 全量备份类型：xtrabackup（物理备份）或 mysqldump（逻辑备份） |
| backup_path | string | 是 | | 全量备份文件路径 |
| target_time | string | 是 | | 目标恢复时间点（格式 YYYY-MM-DD HH:MM:SS，需早于误操作发生时间） |
| binlog_dir | string | 否 | | Binlog 文件所在目录（不填则用实例默认 log_bin 目录） |

## 输出示例
```
=== PITR 时间点恢复方案 ===
实例: 10.0.1.1:3306  备份类型: xtrabackup  目标时间: 2026-08-17 10:00:00
前置: 由 restore-test-check 确认 Binlog 覆盖 [备份时间, 目标时间]

[1] 准备备份: xtrabackup --prepare --target-dir=/backup/full
[2] 还原:     xtrabackup --copy-back --target-dir=/backup/full (维护窗口停库)
[3] 回放Binlog: mysqlbinlog --start-datetime=T1 --stop-datetime="2026-08-17 10:00:00" \
                /data/binlog/mysql-bin.0* | mysql -h 10.0.1.1 -u admin -p
[4] 验证: SELECT COUNT(*) FROM key_table; SELECT @@gtid_executed;
回退: 保留原备份与 Binlog，可重新执行
```

## 安全边界
- 本技能安全等级为 query，仅生成执行 runbook 与命令，不执行实际恢复、不删除 Binlog、不修改或销毁备份文件。
- 生产恢复建议在维护窗口或临时实例先演练；单次执行耗时 ≤3s（仅生成命令），无第三方依赖、无外部资源引用。

## 禁用场景
- 不实际执行恢复操作、不删除 Binlog、不修改或销毁备份文件。
- 不在线直跑生产库恢复，仅产出执行 runbook 与命令步骤。
- 不调用其他 Skill，仅按需手动触发；PITR 可行性校验由 db-mysql-restore-test-check 负责。

## 版本记录
- 2026-08-17 初版：新增 PITR 时间点恢复执行方案生成，补齐企业级容灾中「精确时间点恢复执行」能力空白（可行性校验由 db-mysql-restore-test-check 负责，本技能聚焦执行 runbook 生成）。
