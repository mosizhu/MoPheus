---
name: "db-mysql-binlog-analysis"
description: "MySQL Binlog深度分析技能（只读）。核心能力：Binlog事件解析与审计、PITR时间点恢复方案设计、事务提取与重放、数据变更追踪（CDC）、Binlog格式分析（ROW/STATEMENT/MIXED）、大事务检测、Binlog统计与趋势分析。适用场景：数据误操作恢复、数据审计追踪、CDC数据同步方案设计、大事务排查、Binlog空间增长分析。禁用场景：不执行实际数据恢复操作、不修改Binlog配置、不删除Binlog文件。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "analysis_type"
    type: "string"
    required: true
    default: ""
    desc: "分析类型：audit/pitr/extract/cdc/large_trx/statistics/format"
  - name: "time_range"
    type: "string"
    required: false
    default: ""
    desc: "时间范围（如2024-01-01 10:00:00到2024-01-01 12:00:00）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL Binlog 深度分析

> 深度解析MySQL Binlog，覆盖事件审计、PITR方案设计、事务提取重放、CDC同步、大事务检测与统计分析。

## 核心能力
- Binlog事件解析与审计（who/when/what/detailed change）
- PITR时间点恢复方案设计（精确到秒级恢复）
- 事务提取与重放方案（跨实例数据同步）
- 数据变更追踪（CDC模式分析）
- 大事务检测（影响复制性能的事务定位）
- Binlog统计与趋势分析（生成速率/事务大小/表变更频率）
- Binlog格式分析（ROW/STATEMENT/MIXED适用性评估）

## 适用场景
- 数据误操作恢复（DROP TABLE/DELETE/UPDATE误操作）
- 数据审计追踪（谁在什么时候修改了什么数据）
- CDC数据同步方案设计（Debezium/Canal/Maxwell集成）
- 大事务排查（导致复制延迟的事务定位）
- Binlog空间增长分析与优化

## 禁用场景 / 安全边界
- 不执行实际数据恢复操作（仅产出恢复方案与命令）
- 不修改Binlog配置（binlog_format/binlog_expire_logs_seconds等）
- 不删除Binlog文件
- 不直接解析可能包含敏感数据的Binlog内容

## 前置检查
```sql
-- 检查Binlog是否启用
SELECT @@log_bin, @@binlog_format, @@binlog_row_image;

-- 查看当前Binlog文件列表
SHOW BINARY LOGS;

-- 查看Binlog写入位置
SHOW BINARY LOG STATUS;

-- 查看Binlog相关配置
SELECT 
  @@log_bin AS log_bin_enabled,
  @@binlog_format AS binlog_format,
  @@binlog_row_image AS binlog_row_image,
  @@binlog_expire_logs_seconds AS expire_seconds,
  @@max_binlog_size AS max_size,
  @@binlog_row_event_max_size AS row_event_max_size,
  @@binlog_transaction_compression AS trx_compression,
  @@binlog_transaction_dependency_tracking AS dependency_tracking;
```

## 1. Binlog事件审计（audit）
```bash
# 查看指定Binlog文件的事件概要
mysqlbinlog --base64-output=DECODE-ROWS -v \
  --start-datetime="2024-01-01 10:00:00" \
  --stop-datetime="2024-01-01 12:00:00" \
  /var/lib/mysql/mysql-bin.000123

# 只查看特定数据库的变更
mysqlbinlog --database=orders \
  --base64-output=DECODE-ROWS -v \
  /var/lib/mysql/mysql-bin.000123

# 审计特定表的DML操作
mysqlbinlog --base64-output=DECODE-ROWS -v \
  /var/lib/mysql/mysql-bin.000123 | \
  grep -A5 -B2 "orders"

# 统计各表变更频率
mysqlbinlog --base64-output=DECODE-ROWS -v \
  /var/lib/mysql/mysql-bin.000123 | \
  grep "### UPDATE\|### INSERT\|### DELETE" | \
  awk '{print $3}' | sort | uniq -c | sort -rn
```

```sql
-- 使用SHOW BINLOG EVENTS查看事件
SHOW BINLOG EVENTS IN 'mysql-bin.000123' 
FROM 4 
LIMIT 100;

-- 统计Binlog中的事务数量
SELECT 
  COUNT(DISTINCT CONCAT(INFO, ' ', THREAD_ID)) AS approx_trx_count,
  MIN(START_TIME) AS first_event_time,
  MAX(START_TIME) AS last_event_time
FROM (
  SELECT * FROM (
    SHOW BINLOG EVENTS IN 'mysql-bin.000123'
  ) e
  WHERE EVENT_TYPE = 'Query'
    AND INFO LIKE 'BEGIN%'
) t;
```

## 2. PITR时间点恢复方案（pitr）
```bash
# PITR恢复方案：
# 前提：需要全量备份 + 完整的Binlog链

# 步骤1：恢复全量备份
# xtrabackup --prepare --target-dir=/backup/full
# xtrabackup --copy-back --target-dir=/backup/full

# 步骤2：确定恢复目标时间点
# 假设误操作发生在 2024-01-01 11:30:00
# 需要恢复到 2024-01-01 11:29:59

# 步骤3：确定需要重放的Binlog文件和位置
# 从备份元数据获取起始位置
# cat /backup/full/xtrabackup_binlog_info
# 输出: mysql-bin.000120  1234567

# 步骤4：重放Binlog到目标时间点
mysqlbinlog --start-position=1234567 \
  --stop-datetime="2024-01-01 11:29:59" \
  /var/lib/mysql/mysql-bin.000120 \
  /var/lib/mysql/mysql-bin.000121 \
  /var/lib/mysql/mysql-bin.000122 \
  /var/lib/mysql/mysql-bin.000123 \
  | mysql -u root -p

# 步骤5：验证恢复结果
# SELECT COUNT(*) FROM orders;
# 确认数据恢复到目标时间点
```

```sql
-- 查找误操作的精确Binlog位置
SHOW BINLOG EVENTS IN 'mysql-bin.000123' 
FROM 0 LIMIT 10000;
-- 查找包含 DROP TABLE / DELETE FROM 等危险操作的事件
-- 记录误操作前最后一个正常事务的END_LOG_POS

-- 使用GTID进行精确恢复（如果启用了GTID）
-- 排除误操作事务的GTID
-- 假设误操作GTID为 source_uuid:12345
mysqlbinlog --exclude-gtids='source_uuid:12345' \
  --start-position=1234567 \
  /var/lib/mysql/mysql-bin.000123 \
  | mysql -u root -p
```

## 3. 事务提取与重放（extract）
```bash
# 提取指定时间范围的事务
mysqlbinlog --start-datetime="2024-01-01 10:00:00" \
  --stop-datetime="2024-01-01 11:00:00" \
  --base64-output=DECODE-ROWS -v \
  /var/lib/mysql/mysql-bin.000123 \
  > /tmp/binlog_extract.sql

# 提取指定GTID集合的事务
mysqlbinlog --include-gtids='source_uuid:1000-2000' \
  /var/lib/mysql/mysql-bin.000123 \
  > /tmp/gtid_extract.sql

# 提取并转换为可重放的SQL
mysqlbinlog --base64-output=DECODE-ROWS -vv \
  --database=orders \
  /var/lib/mysql/mysql-bin.000123 \
  | sed 's/### //' > /tmp/replayable_sql.sql

# 重放到目标实例
mysql -h target_host -u root -p < /tmp/replayable_sql.sql
```

## 4. CDC数据同步方案分析（cdc）
```sql
-- 评估CDC方案可行性
SELECT 
  @@binlog_format AS format,          -- ROW模式最适合CDC
  @@binlog_row_image AS row_image,    -- FULL保留完整前后镜像
  @@binlog_row_metadata AS metadata,  -- FULL包含列名信息
  @@server_id AS server_id;

-- CDC工具对比
-- | 工具 | 原理 | 延迟 | 适用场景 |
-- |------|------|------|----------|
-- | Canal | 伪装MySQL从库解析Binlog | 毫秒级 | 阿里系/国内主流 |
-- | Debezium | Kafka Connect + Binlog解析 | 毫秒级 | 云原生/Kafka生态 |
-- | Maxwell | Binlog解析为JSON | 毫秒级 | 轻量级CDC |
-- | AWS DMS | 托管CDC服务 | 秒级 | AWS云迁移 |

-- CDC前置要求检查
-- 1. binlog_format = ROW
-- 2. binlog_row_image = FULL
-- 3. binlog_row_metadata = FULL (MySQL 8.0+)
-- 4. log_bin = ON
-- 5. 创建CDC专用账号（REPLICATION SLAVE, REPLICATION CLIENT权限）

-- 估算CDC所需的Binlog保留时间
SELECT 
  @@binlog_expire_logs_seconds AS current_retention_sec,
  @@binlog_expire_logs_seconds / 3600 AS retention_hours,
  ROUND(@@max_binlog_size / 1024 / 1024, 0) AS max_binlog_mb,
  (SELECT COUNT(*) FROM information_schema.files 
   WHERE file_name LIKE '%mysql-bin%' AND file_type = 'BINARY LOG') AS binlog_files;
```

## 5. 大事务检测（large_trx）
```bash
# 检测大事务（通过Binlog分析）
# 查找超过10MB的事务
mysqlbinlog --base64-output=DECODE-ROWS -v \
  /var/lib/mysql/mysql-bin.000123 | \
  awk '
    /^BEGIN/ { start=1; size=0; }
    start { size += length($0) + 1 }
    /^COMMIT/ { 
      if (size > 10485760) print "Large trx: " size " bytes"
      start=0
    }
  '

# 查找包含大量行变更的事务
mysqlbinlog --base64-output=DECODE-ROWS -v \
  /var/lib/mysql/mysql-bin.000123 | \
  awk '
    /^BEGIN/ { count=0 }
    /^### (INSERT|UPDATE|DELETE)/ { count++ }
    /^COMMIT/ { 
      if (count > 10000) print "Large trx: " count " rows"
    }
  '
```

```sql
-- 通过performance_schema检测当前大事务
SELECT 
  thread.PROCESSLIST_ID AS conn_id,
  thread.PROCESSLIST_USER AS user,
  thread.PROCESSLIST_INFO AS current_query,
  sys.format_time(trx.TIMER_WAIT) AS duration,
  trx.AUTO_COMMIT,
  trx.NUMBER_OF_SAVEPOINTS
FROM performance_schema.events_transactions_current trx
JOIN performance_schema.threads thread ON trx.THREAD_ID = thread.THREAD_ID
WHERE trx.STATE = 'ACTIVE'
  AND trx.TIMER_WAIT > 60000000000000  -- > 60秒
ORDER BY trx.TIMER_WAIT DESC;

-- Binlog写入速率分析
SELECT 
  EVENT_NAME,
  COUNT_STAR,
  sys.format_time(SUM_TIMER_WAIT) AS total_time,
  sys.format_time(AVG_TIMER_WAIT) AS avg_time
FROM performance_schema.events_stages_summary_global_by_event_name
WHERE EVENT_NAME LIKE 'stage/sql/Binlog%'
ORDER BY SUM_TIMER_WAIT DESC;
```

## 6. Binlog统计与趋势分析（statistics）
```sql
-- Binlog文件大小统计
SELECT 
  file_name,
  ROUND(file_size/1024/1024, 2) AS size_mb,
  start_time,
  end_time
FROM (
  SHOW BINARY LOGS
) AS binlog_files
ORDER BY file_name;

-- 估算Binlog生成速率
-- 记录当前位置和时间
SELECT NOW() as snapshot_time;
SHOW BINARY LOG STATUS;
-- 间隔60秒后再记录
-- SELECT NOW() as snapshot_time2;
-- SHOW BINARY LOG STATUS;
-- 计算每秒生成的Binlog字节数

-- Binlog空间占用
SELECT 
  ROUND(SUM(file_size)/1024/1024/1024, 2) AS total_binlog_gb,
  COUNT(*) AS file_count,
  ROUND(AVG(file_size)/1024/1024, 2) AS avg_file_mb,
  ROUND(MAX(file_size)/1024/1024, 2) AS max_file_mb
FROM information_schema.files
WHERE file_type = 'BINARY LOG';

-- 按数据库统计变更频率（通过Binlog分析）
-- 需要使用mysqlbinlog工具解析
-- mysqlbinlog --base64-output=DECODE-ROWS -v mysql-bin.000123 | \
-- grep "### " | grep -oP '(INSERT INTO|UPDATE|DELETE FROM)\s+\K\S+' | \
-- sort | uniq -c | sort -rn | head -20
```

## 7. Binlog格式分析（format）
```sql
-- 当前格式评估
SELECT 
  @@binlog_format AS current_format,
  @@binlog_row_image AS row_image,
  @@binlog_row_metadata AS row_metadata,
  CASE @@binlog_format
    WHEN 'ROW' THEN '推荐：精确记录每行变更，支持CDC，确定性最好'
    WHEN 'STATEMENT' THEN '不推荐：非确定性函数可能导致主从不一致'
    WHEN 'MIXED' THEN '可接受：自动选择，但行为不够明确'
  END AS recommendation;

-- 格式对主从复制的影响
-- | 格式 | 确定性 | CDC支持 | 性能 | 空间占用 |
-- |------|--------|---------|------|----------|
-- | ROW | 最高 | 完整支持 | 中 | 大 |
-- | STATEMENT | 低 | 不支持 | 高 | 小 |
-- | MIXED | 中 | 部分 | 中 | 中 |

-- ROW格式参数优化建议
-- binlog_row_image = FULL（保留完整前后镜像，便于审计）
-- binlog_row_image = MINIMAL（仅保留变更列，节省空间，不利于审计）
-- binlog_row_metadata = FULL（MySQL 8.0+，包含列名信息，便于CDC解析）
```

## 异常处理
- Binlog文件被purge导致无法PITR：提示需要从更早的备份恢复
- mysqlbinlog解析乱码：确认使用了`--base64-output=DECODE-ROWS -v`参数
- Binlog空间不足：建议增大`max_binlog_size`或缩短`binlog_expire_logs_seconds`
- CDC延迟过大：检查网络带宽、大事务、MySQL负载
- 误操作恢复：建议使用GTID模式，可通过`--exclude-gtids`精确排除误操作事务
