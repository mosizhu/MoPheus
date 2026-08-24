---
name: "db-mysql-clean-temp-log"
description: "MySQL临时文件与日志安全清理技能（可控轻量变更）。核心能力：查询临时文件与日志占用、评估可清理项、安全清理过期 slow log/error log（重命名后 FLUSH）、清理 mysql.general_log 表过期记录。适用场景：磁盘空间不足时的日志清理、临时文件整理、过期日志归档前清理、general_log 表瘦身。禁用场景：不清理当前正在写入的活跃日志文件、不清理 Binlog、不删除数据文件或业务表数据；所有清理遵循「先评估、再清理、后验证」，删除前须确认备份。"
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
  - name: "retention_days"
    type: "integer"
    required: false
    default: 7
    desc: "日志/记录保留天数（默认7天，仅清理超过该天数的内容）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 临时文件与日志清理技能

> 负责 MySQL 临时文件和日志的安全清理：临时文件排查、过期日志清理、general_log 表清理。遵循「先评估、再清理、后验证」原则，自包含。

## 核心能力
- 单一职责：临时文件与日志安全清理（可控轻量变更）。

## 适用场景
- 磁盘空间不足时的日志清理、临时文件整理、过期日志归档前清理、general_log 表瘦身。

## 禁用场景 / 安全边界
- 不清理当前正在写入的活跃日志文件、不清理 Binlog、不删除数据文件或业务表数据。
- 所有清理遵循「先评估、再清理、后验证」，general_log 清理前须确认无需保留。
- 仅按需手动触发，单次执行耗时 ≤3s；变更前检查清单 + 回滚思路见下方。

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SHOW STATUS LIKE 'Uptime'` | Uptime > 0 |
| 日志状态 | `SHOW VARIABLES LIKE 'log_error'` | 确认日志路径 |
| 备份 | 确认备份 | 24h内有备份 |
| 磁盘空间 | `df -h` | 使用率 > 80% 才建议清理 |

## 占用查询

```sql
SHOW STATUS LIKE 'Created_tmp%';
SHOW STATUS LIKE 'Tmp%';

-- general_log 表大小与记录数
SELECT table_name,
       ROUND((data_length + index_length) / 1024 / 1024, 2) AS size_mb,
       table_rows
FROM information_schema.tables
WHERE table_schema = 'mysql' AND table_name = 'general_log';
SELECT COUNT(*) FROM mysql.general_log;
SELECT MIN(event_time) AS oldest_record FROM mysql.general_log;
```

## 轻量变更能力

### general_log 表清理
```sql
-- 清理超过保留期的记录（以 retention_days 为准）
DELETE FROM mysql.general_log
WHERE event_time < DATE_SUB(NOW(), INTERVAL 7 DAY);

-- 验证
SELECT COUNT(*) FROM mysql.general_log;
SELECT MIN(event_time) FROM mysql.general_log;
```
> 回滚思路：清理前先 `CREATE TABLE mysql.general_log_bak LIKE mysql.general_log; INSERT INTO ... SELECT ... WHERE event_time < ...;` 留存，便于误删恢复。

### 慢查询/错误日志文件清理（OS层，重命名+FLUSH）
```bash
# 仅当日志文件超过保留期时执行；重命名后 MySQL 会自动创建新日志
SLOW_LOG=$(mysql -e "SHOW VARIABLES LIKE 'slow_query_log_file'" | awk 'NR==2{print $2}')
mv ${SLOW_LOG} ${SLOW_LOG}.$(date +%Y%m%d).bak
mysql -e "FLUSH SLOW LOGS;"

# 错误日志同样可重命名后 FLUSH ERROR LOGS（不删除活跃句柄）
```

### 临时文件目录检查（仅列出，不删除）
```bash
mysql -e "SHOW VARIABLES LIKE 'tmpdir'"
du -sh $(mysql -e "SHOW VARIABLES LIKE 'tmpdir'" | awk 'NR==2{print $2}')
# 仅列出 MySQL 遗留临时文件，人工确认后再处理
# find $(mysql -e "SHOW VARIABLES LIKE 'tmpdir'" | awk 'NR==2{print $2}') -name "#sql*" -mtime +1 -type f -ls
```

## 变更后验证
```sql
SELECT COUNT(*) FROM mysql.general_log;
SHOW VARIABLES LIKE 'slow_query_log_file';
SHOW VARIABLES LIKE 'log_error';
```
```bash
df -h  # 确认释放空间
```

## 异常处理
- 单条操作失败不影响其余项，返回结构化错误提示，不暴露原始报错栈。
- 若 general_log 表不存在（未开启），跳过并提示。
