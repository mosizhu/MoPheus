---
name: "db-mysql-backup-check"
description: "MySQL备份状态与策略检查技能（只读）。核心能力：检查备份文件清单/大小/完整性、备份集元数据与备份方式核对、PITR时间点恢复可行性评估（基于Binlog保留与备份集）、备份策略合理性分析与自动备份开关评估。适用场景：确认备份是否完整可用、评估能否恢复到指定时间点、检查备份策略/保留周期/自动备份开关是否合规。禁用场景：不执行实际备份（mysqldump/xtrabackup）、不执行实际恢复或还原、不删除备份文件、不修改任何配置参数、自包含、单一职责。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "backup_path"
    type: "string"
    required: false
    default: ""
    desc: "备份文件路径（可选）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 备份状态与策略检查

> 本技能以只读检查与可行性评估为主，负责确认备份完整性、可恢复性与策略合理性（含自动备份开关评估）。不执行任何写操作，自包含。

## 核心能力
- 单一职责：备份状态与策略检查。覆盖备份文件清单/大小/完整性预检、备份集元数据核对、PITR 可行性评估、备份策略与保留周期/自动备份开关评估。

## 适用场景
- 确认备份是否完整可用、评估能否恢复到指定时间点。
- 检查备份策略、保留周期、Binlog 归档、自动备份开关（event_scheduler）是否合规。

## 禁用场景 / 安全边界
- 不执行实际备份（mysqldump / xtrabackup --backup）、不执行实际恢复/还原（mysql < backup、xtrabackup --copy-back）。
- 不删除备份文件、不修改任何配置参数（含 binlog_expire_logs_seconds、event_scheduler）。
- 异常时返回友好提示，不暴露原始报错栈；单次执行耗时 ≤3s。

## 备份文件清单与完整性预检

```bash
# 列出备份目录文件与大小
ls -lh <backup_path>

# 检查备份文件是否非空
test -s <backup_file> && echo "非空" || echo "空文件"
```

```sql
-- 查看备份元数据记录（如存在企业备份信息表，查询）
SELECT * FROM mysql.backup_history LIMIT 20;
```

## PITR 可恢复性预检

```sql
-- 查看 Binlog 文件与保留范围
SHOW BINARY LOGS;

-- 查看 Binlog 保留时长配置
SHOW VARIABLES LIKE 'binlog_expire_logs_seconds';
SHOW VARIABLES LIKE 'expire_logs_days';
```

## 备份策略合理性评估
- 评估全量/增量频率、保留周期是否满足 RPO/RTO 要求。
- 评估是否开启 Binlog 归档以支持 PITR。
- 评估备份集与 Binlog 连续性，判断可恢复到的时间范围。
- 评估自动备份开关（event_scheduler）状态与定时备份事件是否存在。

```sql
-- 查看事件调度器与备份相关事件（自动备份开关评估）
SHOW VARIABLES LIKE 'event_scheduler';
SELECT EVENT_NAME, STATUS, INTERVAL_VALUE, INTERVAL_FIELD, LAST_EXECUTED
FROM information_schema.events
WHERE EVENT_NAME LIKE '%backup%' OR EVENT_NAME LIKE '%dump%'
ORDER BY EVENT_SCHEMA, EVENT_NAME;
```

## 异常处理
- 连接失败或权限不足时返回结构化错误提示（错误码 + 中文说明），不暴露原始堆栈。
- 文件检查与 SQL 检查各自独立，单点失败不影响其余检查项。
