---
name: "db-mysql-restore-test-check"
description: "MySQL备份恢复可行性检查技能（只读）。核心能力：备份文件完整性校验、Binlog连续性检查、PITR时间点恢复可行性评估、恢复方案选择（全实例/单库/表级/PITR）与灾备演练前检查。适用场景：备份可恢复性验证、恢复方案评估、灾备演练前检查、Binlog链完整性确认。禁用场景：不执行实际恢复操作、不修改备份文件、不删除备份数据、不清理Binlog、自包含、单一职责。"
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
  - name: "target_time"
    type: "string"
    required: false
    default: ""
    desc: "目标恢复时间（可选，用于PITR评估，格式：YYYY-MM-DD HH:MM:SS）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 备份恢复可行性检查技能

> 负责 MySQL 备份恢复的全链路预检：备份完整性、Binlog 连续性、PITR 可行性、恢复方案评估与灾备演练前检查。本技能为只读，自包含。

## 核心能力
- 单一职责：恢复可行性 / 演练前检查。输出恢复方案选择与 PITR 可行性结论，不执行实际恢复。

## 适用场景
- 备份可恢复性验证、恢复方案评估、灾备演练前检查、Binlog 链完整性确认。

## 禁用场景 / 安全边界
- 不执行实际的数据恢复操作、不修改或删除备份文件、不清理 Binlog。
- 异常时返回友好提示，不暴露原始报错栈；单次执行耗时 ≤3s。

## 恢复可行性检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 备份文件存在 | OS文件检查 | 文件存在且大小>0 |
| 备份文件完整 | 文件头/尾校验 | 包含有效SQL头或XtraBackup元数据 |
| Binlog存在 | `SHOW BINARY LOGS` | 有Binlog且未清理 |
| Binlog连续 | GTID/position对比 | 备份点与Binlog衔接 |

## 备份文件完整性校验

```bash
# 检查 mysqldump 备份文件头（应包含MySQL版本和dump时间）
head -n 20 /backup/path/backup.sql | grep -E "MySQL dump|Host:|Server version"
# 检查备份文件尾（应包含Dump completed）
tail -n 5 /backup/path/backup.sql | grep "Dump completed"
# 检查 XtraBackup 备份元数据
cat /backup/path/xtrabackup_info
cat /backup/path/xtrabackup_checkpoints
```

## Binlog连续性检查

```sql
SHOW BINARY LOGS;
SHOW MASTER STATUS;
SHOW VARIABLES LIKE 'binlog_expire_logs_seconds';
SHOW VARIABLES LIKE 'expire_logs_days';
SHOW VARIABLES LIKE 'gtid_mode';  -- GTID模式连续性核对
SHOW BINARY LOGS LIMIT 1;         -- 最早Binlog
```

## PITR恢复可行性评估

```sql
-- 在MySQL中查询Binlog事件时间范围（需 mysqlbinlog 工具解析具体事件）
SELECT EVENT_NAME, COUNT_STAR, SUM_TIMER_WAIT
FROM performance_schema.events_statements_summary_by_digest
WHERE LAST_SEEN > DATE_SUB(NOW(), INTERVAL 1 DAY);
```

## 恢复方案选择

| 场景 | 推荐方案 | 前提条件 |
|------|----------|----------|
| 全实例恢复 | XtraBackup + Binlog | 有完整物理备份+连续Binlog |
| 单库恢复 | mysqldump + 部分Binlog | 有逻辑备份+Binlog包含该库事件 |
| PITR恢复 | 全备 + Binlog到指定时间点 | 备份时间点 ≤ 目标恢复时间 ≤ 当前时间 |
| 表级恢复 | mysqldump单表 + INSERT | 有单表备份或可从从库提取 |

### PITR可行性检查流程
1. 确认备份时间点 T1；2. 确认目标恢复时间点 T2；3. 确认当前时间 T3；
4. 检查条件：T1 ≤ T2 ≤ T3；5. 检查 Binlog 是否覆盖 [T1, T2] 区间；
6. 输出：可行/不可行 + 缺失的 Binlog 范围。

## 异常处理
- 单点检查失败不影响其余检查项，整体返回结构化结论。
- 连接失败或权限不足返回友好提示，不暴露原始报错栈。
