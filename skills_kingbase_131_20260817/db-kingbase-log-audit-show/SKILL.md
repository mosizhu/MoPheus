---
name: "db-kingbase-log-audit-show"
description: "Kingbase日志查询与审计查看技能。核心能力：日志配置查询、慢查询日志统计分析、WAL日志状态查询、连接日志状态、日志轮转配置查询、sys_audit审计轨迹查询。适用场景：错误日志排查、慢查询日志分析、WAL信息查询、审计日志查看、等保合规审计。禁用场景：不修改日志配置、不清理日志文件。"
version: "v1.0.0"
tags:
  - "db-security"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
  - name: "log_type"
    type: "string"
    required: false
    default: ""
    desc: "日志类型：error/slow/wal/audit（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 日志查询与审计查看

> 负责Kingbase日志配置查询与审计查看：日志配置参数、慢查询日志统计、WAL日志状态、连接日志、日志轮转配置、sys_audit审计轨迹查询。本技能安全等级为 query，仅执行查询操作，不修改日志配置、不清理日志文件。

---

## 一、推理框架：日志审计链

```
用户需要日志查询/审计分析
    |
    v
[步骤1] 日志配置采集
    | 日志路径、级别、格式、审计扩展状态
    v
[步骤2] 按类型分析日志
    | error → 错误频率与模式
    | slow → 慢查询TOP统计
    | wal → WAL生成量与归档状态
    | audit → sys_audit审计轨迹查询
    v
[步骤3] 输出审计报告（不修改日志配置）
```

---

## 二、日志配置查询

```sql
-- 查看所有日志相关配置
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE 'log_%'
ORDER BY name;

-- 查看日志文件位置
SELECT name, setting FROM sys_settings WHERE name IN ('log_directory', 'log_filename', 'data_directory');

-- 查看日志输出格式
SELECT name, setting FROM sys_settings WHERE name LIKE 'log_destination%';

-- 查看日志轮转配置
SELECT name, setting, unit
FROM sys_settings
WHERE name IN ('log_rotation_age', 'log_rotation_size', 'log_truncate_on_rotation', 'logging_collector')
ORDER BY name;
```

---

## 三、慢查询日志统计

```sql
-- 使用sys_stat_statements查看慢查询（需先安装扩展）
-- 检查扩展是否已安装
SELECT extname, extversion FROM sys_extension WHERE extname = 'sys_stat_statements';

-- 如已安装，查询慢SQL TOP20
SELECT queryid, LEFT(query, 120) AS query_preview,
       calls,
       ROUND(total_exec_time::numeric, 2) AS total_ms,
       ROUND(mean_exec_time::numeric, 2) AS avg_ms,
       ROUND(max_exec_time::numeric, 2) AS max_ms,
       rows
FROM sys_stat_statements
WHERE mean_exec_time > 1000  -- 平均执行时间超过1秒
ORDER BY total_exec_time DESC
LIMIT 20;

-- 慢查询配置参数核查
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name IN ('log_min_duration_statement', 'log_statement', 'log_duration', 'log_min_messages')
ORDER BY name;
```

> 评估建议：如慢查询日志未开启，建议DBA评估后设置 `log_min_duration_statement`（如1000毫秒）用于慢SQL采集。此为配置变更，需走变更流程。

---

## 四、WAL日志查询

```sql
-- 查看WAL归档状态
SELECT archived_count, last_archived_wal, last_archived_time,
       failed_count, last_failed_wal, last_failed_time,
       stats_reset
FROM sys_stat_archiver;

-- 查看当前WAL位置
SELECT sys_current_wal_lsn() AS current_lsn,
       sys_walfile_name(sys_current_wal_lsn()) AS current_wal_file;

-- 查看WAL配置参数
SELECT name, setting, unit
FROM sys_settings
WHERE name LIKE 'wal%'
   OR name IN ('max_wal_size', 'min_wal_size', 'checkpoint_timeout', 'checkpoint_completion_target')
ORDER BY name;

-- 查看WAL发送与接收状态（主库）
SELECT client_addr, state, sent_lsn, write_lsn, flush_lsn, replay_lsn,
       sys_wal_lsn_diff(sent_lsn, replay_lsn) AS replay_lag_bytes
FROM sys_stat_replication;
```

---

## 五、连接日志与活动查询

```sql
-- 查看当前连接状态
SELECT datname, usename, client_addr, client_port, backend_start, state,
       wait_event_type, wait_event,
       LEFT(query, 80) AS query_preview
FROM sys_stat_activity
WHERE backend_type = 'client backend'
ORDER BY backend_start DESC
LIMIT 50;

-- 查看连接数统计
SELECT datname, COUNT(*) AS conn_count
FROM sys_stat_activity
WHERE backend_type = 'client backend'
GROUP BY datname
ORDER BY conn_count DESC;

-- 查看连接日志配置
SELECT name, setting
FROM sys_settings
WHERE name IN ('log_connections', 'log_disconnections', 'log_hostname', 'log_line_prefix')
ORDER BY name;
```

> 等保合规建议：建议开启 `log_connections` 和 `log_disconnections` 记录连接审计日志。此为配置变更，需走变更流程。

---

## 六、sys_audit 审计轨迹查询（等保合规）

```sql
-- 检查sys_audit扩展是否已安装
SELECT extname, extversion, nspname
FROM sys_extension e
JOIN sys_namespace n ON e.extnamespace = n.oid
WHERE extname LIKE '%audit%';

-- 检查审计相关配置参数
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE '%audit%'
ORDER BY name;

-- 如已启用审计，查询审计记录（示例，实际表名和字段以实际版本为准）
-- 注：Kingbase审计功能根据版本不同可能使用sys_audit、syslog或其他审计机制
-- 以下查询基于通用审计模式，实际需以部署版本为准

-- 审计记录统计（如使用sys_audit表）
SELECT 
    CASE 
        WHEN EXISTS (SELECT 1 FROM sys_extension WHERE extname = 'sys_audit') 
        THEN 'sys_audit扩展已安装'
        ELSE 'sys_audit扩展未安装'
    END AS audit_status,
    (SELECT count(*) FROM sys_available_extensions WHERE name LIKE '%audit%') AS available_audit_extensions;

-- 查看审计相关可用扩展
SELECT name, default_version, installed_version, comment
FROM sys_available_extensions
WHERE name LIKE '%audit%'
   OR comment LIKE '%审计%';

-- 检查是否配置了审计相关参数
SELECT name, setting
FROM sys_settings
WHERE name LIKE '%audit%'
   OR name LIKE '%log_statement%'
   OR name LIKE '%log_connections%'
ORDER BY name;
```

> **等保合规说明**：
> - 三级等保要求数据库需具备审计功能，覆盖用户登录、数据操作、权限变更等关键操作
> - Kingbase可通过 `sys_audit` 扩展或内置审计机制实现
> - 审计日志应独立存储、定期备份、保留周期不少于6个月
> - 审计内容建议包括：登录成功/失败、DDL操作、DML操作、权限变更、配置变更
> - 如未启用审计功能，建议DBA评估后开启。此为配置变更，需走变更流程

---

## 七、错误日志状态评估

```sql
-- 查看错误日志相关配置
SELECT name, setting
FROM sys_settings
WHERE name IN ('log_min_messages', 'log_error_verbosity', 'log_line_prefix', 'log_directory')
ORDER BY name;

-- 查看数据库级错误统计
SELECT datname,
       xact_commit,
       xact_rollback,
       deadlocks,
       temp_files,
       temp_bytes
FROM sys_stat_database
WHERE datname NOT IN ('template0', 'template1')
ORDER BY datname;

-- 最近错误日志评估（通过日志文件大小和修改时间间接评估）
-- 需在OS层执行：ls -lht $KINGBASE_DATA/sys_log/ | head -10
```

---

## 八、日志审计报告模板

```
=== Kingbase日志审计报告 ===
【日志配置】
1. 日志收集器: [开启/关闭]
2. 日志输出格式: [stderr/csvlog/syslog]
3. 日志目录: <log_directory>
4. 慢查询阈值: <log_min_duration_statement>
5. 连接日志: [开启/关闭]

【审计状态】
6. sys_audit扩展: [已安装/未安装]
7. 审计参数: <audit相关参数列表>
8. 等保合规: [合规/待整改]

【慢查询统计】
9. TOP慢SQL数量: X条
10. 最耗时SQL: <SQL摘要>

【WAL状态】
11. 归档状态: [正常/异常]
12. 失败次数: X次

【建议】
- 审计相关整改建议...
- 慢查询优化建议...
```

---

## 九、版本兼容性说明（V8R6 vs V9）

Kingbase V8R6 与 V9 版本在日志与审计相关系统视图上存在差异，日志审计查询时请注意：

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_statements 列名 | total_time / mean_time | total_exec_time / mean_exec_time | V9重命名了时间相关列 |
| sys_stat_statements 列名 | stddev_time | stddev_exec_time | V9重命名了标准差列 |
| sys_stat_wal 视图 | 不存在 | 存在 | V9新增WAL统计视图 |
| sys_audit 审计机制 | 基础审计 | 增强审计 | V9审计功能更完善，表结构可能不同 |

**适配策略**：
- 慢查询统计查询需根据版本选择 sys_stat_statements 的时间列
- V8R6 使用 total_time / mean_time / stddev_time
- V9 使用 total_exec_time / mean_exec_time / stddev_exec_time
- WAL日志查询中，sys_stat_wal 视图仅V9可用
- sys_audit 审计表结构因版本不同可能有差异，查询前需确认
- 日志配置查询（sys_settings）两版本基本兼容

**版本检测SQL**：
```sql
-- 获取Kingbase版本
SELECT version();

-- 检查sys_stat_statements列名（判断V8R6还是V9风格）
SELECT column_name 
FROM information_schema.columns 
WHERE table_name = 'sys_stat_statements' 
  AND column_name LIKE '%time%'
ORDER BY column_name;

-- 检查sys_audit相关表是否存在
SELECT table_name 
FROM information_schema.tables 
WHERE table_name LIKE '%audit%';
```

## 十、异常处理与边界

- 若sys_stat_statements扩展未安装，提示用户评估是否需要安装，不自动执行CREATE EXTENSION。
- 若sys_audit扩展未安装，输出审计功能未启用的评估建议，不自动启用审计。
- 若查询执行失败，捕获异常并提示用户检查实例连接与权限，不向上抛出原始堆栈信息。
- 本技能安全等级为 query，仅执行查询操作，不修改任何日志配置、不清理日志文件。
- 所有配置变更建议均输出给DBA评估，由DBA按变更流程执行。

> **适用场景**: 错误日志排查、慢查询日志分析、WAL信息查询、审计日志查看、等保合规审计检查
