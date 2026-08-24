---
name: "db-mysql-pitr-recovery-plan"
description: "用于生成 MySQL 时间点恢复（PITR，Point-In-Time Recovery）执行方案与命令序列，基于全量备份（XtraBackup 或 mysqldump）+ Binlog 回放至指定时间点，产出「准备全量备份 -> 还原 -> mysqlbinlog 按 --stop-datetime 提取并应用」的标准化 runbook。适用场景：当需要将实例恢复到某误操作/数据损坏发生前的精确时间点、生成 PITR 执行命令序列、规划全量备份加 Binlog 的定点恢复时触发。禁用场景：本技能为方案/命令生成，严禁实际执行恢复、不删除 Binlog、不修改或销毁备份文件、不在线直跑恢复，仅产出执行方案与命令步骤；PITR 可行性校验（备份/Binlog 连续性）由 db-mysql-restore-test-check 负责，本技能不调用其他 Skill。"
version: "v1.0.0"
tags: "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "待恢复实例地址（host:port）"
  - name: "backup_type"
    type: "string"
    required: false
    default: "xtrabackup"
    desc: "全量备份类型：xtrabackup（物理备份）或 mysqldump（逻辑备份）"
  - name: "backup_path"
    type: "string"
    required: true
    default: ""
    desc: "全量备份文件路径"
  - name: "target_time"
    type: "string"
    required: true
    default: ""
    desc: "目标恢复时间点（格式 YYYY-MM-DD HH:MM:SS，需早于误操作发生时间）"
  - name: "binlog_dir"
    type: "string"
    required: false
    default: ""
    desc: "Binlog 文件所在目录（不填则用实例默认 log_bin 目录）"
support_db: "mysql"
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 时间点恢复（PITR）执行方案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出 PITR 执行命令序列，不直接执行恢复。PITR 可行性校验（备份完整性、Binlog 连续性、[备份时间,目标时间]覆盖）由 db-mysql-restore-test-check 负责；本技能不调用其他 Skill。

## 核心能力
- 生成 MySQL 时间点恢复执行方案：基于全量备份 + Binlog 回放至 target_time，产出「物理/逻辑备份准备还原 -> mysqlbinlog 按 --start-datetime/--stop-datetime 提取 binlog -> 应用至实例」的标准化 runbook，并给出执行前检查、目标时间选取要点、回退与验证步骤。

## 适用场景
- 需将实例恢复到某误操作（误删/误改/数据损坏）发生前的精确时间点。
- 生成 PITR 执行命令序列（XtraBackup 或 mysqldump + Binlog）。
- 规划全量备份加 Binlog 的定点恢复演练或真实恢复。

## 禁用场景 / 安全边界
- 不实际执行恢复、不删除 Binlog、不修改或销毁备份文件。
- 不在线直跑恢复（尤其生产库），仅产出执行 runbook 与命令。
- 不调用其他 Skill，仅按需手动触发，仅产出方案与命令。

## 执行逻辑（方案生成步骤）
1. 读取 instance_host / backup_type / backup_path / target_time / binlog_dir。
2. 提示先完成可行性校验（由 db-mysql-restore-test-check 负责）：确认备份时间点 T1 ≤ target_time ≤ 当前时间 T3，且 Binlog 覆盖 [T1, target_time]。
3. 按 backup_type 生成「准备并还原全量备份」步骤（XtraBackup：--prepare + copy-back；mysqldump：直接导入）。
4. 生成 Binlog 回放步骤：mysqlbinlog 以 --start-datetime=T1（或首个 binlog 起点） --stop-datetime=target_time 提取并管道应用。
5. 生成目标时间选取要点（target_time 必须早于坏事务提交时间，避免回放过界）与异常事务处理（--stop-position 精确到 GTID/position）。
6. 生成恢复后验证（数据核对、GTID 集）与回退提示（保留原备份与 Binlog 即可重来）。
7. 输出结构化 runbook。

## 方案模板输出（命令仅生成，不执行）

### 执行前检查（建议先由 restore-test-check 校验）
```sql
SHOW BINARY LOGS;                       -- 确认 Binlog 覆盖目标时间区间
SHOW MASTER STATUS;
SHOW VARIABLES LIKE 'gtid_mode';        -- 建议记录 GTID 集以便精确定位
```

### 路径A：XtraBackup 物理备份 + Binlog（推荐，大数据量）
```bash
# 1) 准备备份（回放 redo 至一致性状态，可重复执行）
xtrabackup --prepare --target-dir=<backup_path>

# 2) 停库后还原备份到数据目录（生产请在维护窗口、临时实例执行）
#    systemctl stop mysqld
#    xtrabackup --copy-back --target-dir=<backup_path>
#    chown -R mysql:mysql <datadir>
#    systemctl start mysqld

# 3) 回放 Binlog 至目标时间点（不含 target_time 之后的事务）
mysqlbinlog \
  --start-datetime="<T1>" \
  --stop-datetime="<target_time>" \
  <binlog_dir>/mysql-bin.0* \
  | mysql -h <instance_host> -u <admin> -p

# 若需精确到某个坏事务之前，改用 --stop-position / --stop-gtid-set
#   mysqlbinlog --stop-gtid-set="<坏事务之前的 GTID 集>" ... | mysql ...
```

### 路径B：mysqldump 逻辑备份 + Binlog（小数据量/单库）
```bash
# 1) 还原全量逻辑备份
mysql -h <instance_host> -u <admin> -p <db> < <backup_path>

# 2) 回放 Binlog 至目标时间点
mysqlbinlog \
  --start-datetime="<T1>" \
  --stop-datetime="<target_time>" \
  <binlog_dir>/mysql-bin.0* \
  | mysql -h <instance_host> -u <admin> -p <db>
```

### 恢复后验证
```sql
-- 核对关键表行数 / 校验点数据
SELECT COUNT(*) FROM <key_table>;
-- 核对 GTID 已执行集符合预期（未包含坏事务）
SELECT @@gtid_executed;
```

## 关键边界
- target_time 必须**早于**误操作/坏事务的提交时间；若设晚于坏事务，坏数据仍被回放进来。拿不准时偏向略早，宁可少恢复再补。
- 跨库一致性：单实例多库场景下，PITR 按实例级 binlog 回放，无法只恢复单个库到不同时间点而保持其余库不变（单库定点恢复需依赖该库的独立 binlog 过滤或单库备份）。
- 物理备份恢复需停库替换数据目录；建议在临时实例先演练，确认无误再对生产执行，降低风险。
- PITR 不替代延迟从库：延迟从库适合「滞后窗口内」的快速单表补救，PITR 适合更长时间跨度、更精确的定点恢复，二者互补。

## 异常处理
- backup_type 缺失：默认 xtrabackup，并提示两种方式命令差异。
- target_time 格式错误（非 YYYY-MM-DD HH:MM:SS）：提示补全标准格式，不生成回放命令。
- binlog_dir 缺失：提示使用实例默认 log_bin 目录，或先 SHOW VARIABLES LIKE 'log_bin_basename' 确认路径。
- 可行性不满足（备份晚于目标时间 / Binlog 不连续）：提示先由 db-mysql-restore-test-check 做可行性校验；本技能不调用其他 Skill。

## 输出格式
结构化 runbook 文档，包含：执行前检查、全量备份准备还原步骤（按备份类型）、Binlog 回放至目标时间命令、目标时间选取要点、恢复后验证、回退提示（保留原备份与 Binlog 即可重跑）。
