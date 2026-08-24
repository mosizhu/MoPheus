---
name: "db-mysql-auto-backup-switch"
description: "MySQL自动备份策略启停开关技能（可控轻量变更）。核心能力：查询当前自动备份配置、开启/关闭事件调度器（event_scheduler）、启用/禁用定时备份事件、调整备份保留周期（保留策略表）。适用场景：自动备份策略管理、定时备份启停、备份周期调整、维护窗口暂停备份。禁用场景：不执行实际备份操作（mysqldump/xtrabackup）、不删除已有备份文件、不修改外部备份工具配置；所有变更有检查清单与回滚。"
version: "v1.0.0"
tags: db-ops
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
  - name: "action"
    type: "string"
    required: false
    default: ""
    desc: "操作：show/enable/disable/create/delete（可选）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 自动备份策略启停开关技能

> 负责 MySQL 自动备份策略的管理：事件调度器控制、定时备份事件管理、备份保留周期调整。本技能自包含。

## 核心能力
- 单一职责：自动备份策略启停与保留周期管理（可控轻量变更）。

## 适用场景
- 自动备份策略的启停管理、定时备份事件的创建/启用/禁用、备份周期和保留周期调整、维护窗口期间暂停备份。

## 禁用场景 / 安全边界
- 不执行实际备份操作（mysqldump / xtrabackup）、不删除已有备份文件、不修改外部备份工具配置。
- 所有变更前有检查清单、后有验证、可追溯可回滚；仅按需手动触发。

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SHOW STATUS LIKE 'Uptime'` | Uptime > 0 |
| 事件调度器 | `SHOW VARIABLES LIKE 'event_scheduler'` | 确认当前状态 |
| 备份空间 | OS检查 | 备份目录剩余空间 > 20% |
| 现有事件 | `information_schema.events` | 了解现有配置 |

## 当前备份配置查询

```sql
SHOW VARIABLES LIKE 'event_scheduler';

SELECT EVENT_NAME, EVENT_SCHEMA, STATUS, EVENT_TYPE,
       INTERVAL_VALUE, INTERVAL_FIELD, LAST_EXECUTED, STARTS, ENDS
FROM information_schema.events
WHERE EVENT_NAME LIKE '%backup%' OR EVENT_NAME LIKE '%dump%'
ORDER BY EVENT_SCHEMA, EVENT_NAME;

SELECT EVENT_SCHEMA, EVENT_NAME, STATUS, EVENT_TYPE,
       CONCAT(INTERVAL_VALUE, ' ', INTERVAL_FIELD) AS execute_interval, LAST_EXECUTED
FROM information_schema.events
ORDER BY EVENT_SCHEMA, EVENT_NAME;
```

## 轻量变更能力

### 事件调度器启停
```sql
SET GLOBAL event_scheduler = ON;   -- 开启
SET PERSIST event_scheduler = ON;
-- SET GLOBAL event_scheduler = OFF;  -- 维护窗口关闭
-- SET PERSIST event_scheduler = OFF;
SHOW VARIABLES LIKE 'event_scheduler';
```
**回滚**: `SET PERSIST event_scheduler = <原值>;`

### 启用/禁用特定事件
```sql
ALTER EVENT daily_backup DISABLE;  -- 暂停备份
ALTER EVENT daily_backup ENABLE;   -- 恢复备份
SELECT EVENT_NAME, STATUS FROM information_schema.events WHERE EVENT_NAME = 'daily_backup';
```
**回滚**: `ALTER EVENT daily_backup <ENABLE|DISABLE>;`

### 备份保留周期调整
```sql
CREATE TABLE IF NOT EXISTS dba.backup_retention_policy (
    policy_id INT PRIMARY KEY AUTO_INCREMENT,
    backup_type VARCHAR(50) NOT NULL,
    retention_days INT NOT NULL DEFAULT 7,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);
INSERT INTO dba.backup_retention_policy (backup_type, retention_days)
VALUES ('daily', 7), ('weekly', 30), ('monthly', 90)
ON DUPLICATE KEY UPDATE retention_days = VALUES(retention_days);
SELECT * FROM dba.backup_retention_policy;
```

## 变更后验证
```sql
SHOW VARIABLES LIKE 'event_scheduler';
SELECT EVENT_NAME, STATUS, LAST_EXECUTED FROM information_schema.events WHERE EVENT_NAME = 'daily_backup';
SELECT * FROM dba.backup_retention_policy;
```

## 异常处理
- 单条操作失败返回结构化错误提示，不暴露原始报错栈。
- 删除事件（DROP EVENT）为高风险，默认仅输出命令、不自动执行，须人工确认。
