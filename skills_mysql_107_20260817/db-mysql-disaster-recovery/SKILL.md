---
name: "db-mysql-disaster-recovery"
description: "MySQL灾难恢复方案技能。覆盖主库故障切换、PITR时间点恢复、备份恢复、跨机房容灾切换的完整方案与步骤。禁用场景：不实际执行恢复操作、不修改集群配置、仅产出恢复方案与命令步骤、不调用其他Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "recovery_type"
    type: "string"
    required: true
    default: ""
    desc: "恢复类型：switch（故障切换）/pitr（时间点恢复）/xtrabackup（物理备份恢复）/mysqldump（逻辑备份恢复）/cross_dc（跨机房切换）"
  - name: "target_time"
    type: "string"
    required: false
    default: ""
    desc: "PITR恢复目标时间点（如2026-08-15 10:30:00）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---
# MySQL 灾难恢复方案

## 核心能力

覆盖主库故障切换(MGR/MHA/主从)、PITR时间点恢复(Binlog)、物理备份恢复(XtraBackup)、逻辑备份恢复(mysqldump)、跨机房容灾切换的完整灾难恢复方案。

## 适用场景

- 主库故障灾难恢复
- 数据误删/误改的时间点恢复
- 跨机房容灾切换
- 灾备演练方案准备

## 禁用场景

- 不实际执行恢复操作
- 不修改集群配置
- 仅产出恢复方案与命令步骤

## 恢复方案矩阵

| 场景 | 方案 | RTO | RPO | 数据丢失 |
|------|------|-----|-----|---------|
| 主库宕机 | MGR自动切换/从库提升 | 10-120s | 0-秒级 | 取决于同步模式 |
| 数据误删 | PITR恢复(Binlog) | 30-180min | 0 | 恢复到误操作前 |
| 存储损坏 | XtraBackup恢复 | 1-4h | 备份间隔 | 最后备份后数据 |
| 机房故障 | 跨机房DNS切换 | 5-15min | 0-秒级 | 取决于同步模式 |
| 数据损坏 | mysqldump恢复 | 1-8h | 逻辑备份间隔 | 逻辑备份后数据 |

## 恢复查询参考

### 1. 主库故障切换

```sql
-- 检查从库状态
SHOW REPLICA STATUS\G
-- 或 5.7: SHOW SLAVE STATUS\G

-- 检查GTID执行位置
SELECT @@GLOBAL.gtid_executed;

-- 确认从库已追平
SELECT Master_Log_File, Read_Master_Log_Pos, Relay_Master_Log_File, Exec_Master_Log_Pos,
       Seconds_Behind_Source
FROM performance_schema.replication_connection_status
JOIN performance_schema.replication_applier_status;

-- 提升从库为主库
-- STOP REPLICA; RESET REPLICA ALL;
-- SET GLOBAL read_only = OFF;
```

### 2. PITR时间点恢复

```bash
# 步骤1: 恢复最近的全量备份
# xtrabackup --copy-back --target-dir=/backup/full_20260815/

# 步骤2: 确定恢复时间点（通过Binlog分析）
# mysqlbinlog --start-datetime="2026-08-15 10:00:00" --stop-datetime="2026-08-15 10:30:00" \
#   /var/lib/mysql/binlog.000123 | mysql -u root -p

# 步骤3: 使用GTID精确恢复
# mysqlbinlog --skip-gtids=true --include-gtids='uuid:1-100' \
#   /var/lib/mysql/binlog.000123 | mysql -u root -p

# 步骤4: 验证恢复
SELECT COUNT(*) FROM critical_table;
```

### 3. 跨机房容灾切换

```sql
-- 切换前检查
SHOW REPLICA STATUS\G
SELECT Seconds_Behind_Source;
SELECT @@GLOBAL.gtid_executed;

-- MGR切换
-- SELECT * FROM performance_schema.replication_group_members;
-- SELECT group_replication_switch_to_primary_mode();

-- DNS/Proxy切换后验证
-- 1. 确认新主库可写: SHOW VARIABLES LIKE 'read_only';
-- 2. 验证数据完整性: SELECT COUNT(*) FROM key_tables;
-- 3. 检查复制状态: SHOW REPLICA STATUS\G
```

## 输出格式

恢复方案包含：灾难场景识别、恢复方案选择、前置检查清单、恢复步骤序列、验证步骤、回退方案、业务影响评估。
