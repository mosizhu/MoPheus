---
name: "db-kingbase-auto-backup-switch"
description: "Kingbase自动备份策略启停开关技能。核心能力：查询当前自动备份配置、开启/关闭归档模式、创建/删除定时备份任务、调整备份保留周期。适用场景：自动备份策略管理、归档模式启停、备份周期调整、维护窗口暂停备份。禁用场景：不执行实际备份操作、不删除已有备份文件、不修改备份工具配置。"
version: "v1.0.0"
tags:
  - "db-modify"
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
  - name: "action"
    type: "string"
    required: false
    default: ""
    desc: "操作：show/enable/disable/create/delete（可选）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 自动备份策略启停开关技能

---

## 〇、Kingbase配置文件命名说明

> ⚠️ **重要**: Kingbase的配置文件命名与PostgreSQL不同！

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件(ALTER SYSTEM) | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |
| 认证配置文件 | `sys_hba.conf` | ~~`pg_hba.conf`~~ |

```sql
-- 查询Kingbase数据目录
SELECT name, setting FROM sys_settings WHERE name = 'data_directory';
```

> 所有ALTER SYSTEM修改的参数存储在`kingbase.auto.conf`中,需执行`SELECT sys_reload_conf();`重新加载。


> 负责Kingbase自动备份策略的管理：归档模式控制、WAL归档配置、定时备份任务管理、备份保留周期调整。

---

## 一、推理框架：备份策略管理决策链

```
需要管理自动备份
        |
    检查归档模式
    /           \
  已启用        未启用
  |             |
查看WAL归档   评估是否启用
    |             |
管理归档配置  开启归档模式
    |             |
调整周期      创建定时任务
    |
验证配置
```

---

## 二、当前备份配置查询

```sql
-- 查看归档模式状态
SHOW archive_mode;

-- 查看归档命令配置
SHOW archive_command;

-- 查看WAL级别
SHOW wal_level;

-- 查看归档超时
SHOW archive_timeout;

-- 查看WAL归档统计
SELECT archived_count, failed_count, last_archived_wal, last_archived_time,
       last_failed_wal, last_failed_time, stats_reset
FROM sys_stat_archiver;

-- 查看所有定时任务（如使用sys_cron或sys_cron扩展）
-- SELECT * FROM sys_cron.job;
-- 或 SELECT * FROM cron.job;
```

---

## 三、标准化轻量变更能力

> 本章节提供可控轻量变更操作，遵循「可回滚、可留痕、无高危、轻量化」原则。

### 3.1 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `sys_stat_activity` | 实例正常运行 |
| 归档模式 | `SHOW archive_mode;` | 确认当前状态 |
| 备份空间 | OS检查 | 归档目录剩余空间 > 20% |
| 当前WAL | `sys_current_wal_lsn()` | 可正常生成WAL |

### 3.2 归档模式启停控制（需重启 · 门禁式，禁止自动执行）

> ⛔ **硬红线**：`archive_mode` 与 `wal_level` 均为需重启实例才能生效的核心参数。本技能**绝不自动执行** `ALTER SYSTEM SET archive_mode = 'on'` / `wal_level = 'replica'`，也**绝不自动重启实例**。任何 archive_mode 变更必须经人工确认，并在维护窗口由人工执行重启。

**门禁式手动步骤（需人工确认 + 维护窗口重启）**：

```sql
-- 步骤1：记录当前配置（可追溯）
SHOW archive_mode;
SHOW archive_command;
SHOW wal_level;

-- 步骤2：生成变更方案（仅记录配置，不自动执行、不自动重启）
--   待人工在 kingbase.auto.conf / kingbase.conf 确认后，重启实例方可生效：
--   ALTER SYSTEM SET archive_mode = 'on';
--   ALTER SYSTEM SET wal_level = 'replica';
--   ALTER SYSTEM SET archive_command = 'test ! -f /backup/wal/%f && cp %p /backup/wal/%f';

-- 步骤3：由人工在维护窗口重启实例使 archive_mode / wal_level 生效
--   重启前须由 DBA 二次确认；本技能不触达任何重启动作

-- 步骤4：reload 生效部分（archive_command 可 reload，由人工确认后执行）
SELECT sys_reload_conf();

-- 步骤5：验证
SHOW archive_mode;
SHOW archive_command;
SHOW wal_level;
```

**回滚**（同样需重启，须人工确认并在维护窗口执行）：
```sql
-- ALTER SYSTEM SET archive_mode = 'off';
-- ALTER SYSTEM SET archive_command = '';
-- 重启实例后验证：SHOW archive_mode; SHOW archive_command;
```

### 3.3 WAL归档路径配置

```sql
-- 查看当前归档命令
SHOW archive_command;

-- 配置归档到本地目录
ALTER SYSTEM SET archive_command = 'test ! -f /backup/wal/%f && cp %p /backup/wal/%f';

-- 配置归档到远程存储（示例：通过rsync）
-- ALTER SYSTEM SET archive_command = 'rsync -a %p backup-server:/backup/wal/%f';

-- 配置归档超时（秒）
ALTER SYSTEM SET archive_timeout = '60';

-- 重载配置
SELECT sys_reload_conf();

-- 验证
SHOW archive_command;
SHOW archive_timeout;
```

**回滚**: `ALTER SYSTEM SET archive_command = '<原值>'; SELECT sys_reload_conf();`

### 3.4 定时备份任务管理（使用sys_cron或sys_cron）

```sql
-- 查看sys_cron扩展是否安装
SELECT * FROM sys_extension WHERE extname = 'cron';

-- 安装sys_cron扩展（如未安装）
-- CREATE EXTENSION IF NOT EXISTS sys_cron;

-- 查看现有定时任务
-- SELECT jobid, schedule, command, nodename, nodeport, database, username, active, jobname
-- FROM cron.job;

-- 创建每日自动备份任务（示例：调用sys_dump）
-- SELECT cron.schedule('daily_backup', '0 2 * * *', 'SELECT sys_backup_start()');

-- 启用/禁用任务
-- SELECT cron.alter_job(jobid, active := false);
-- SELECT cron.alter_job(jobid, active := true);

-- 删除任务
-- SELECT cron.unschedule('daily_backup');
```

### 3.5 备份保留周期调整

```sql
-- 创建备份元数据跟踪表（如不存在）
CREATE TABLE IF NOT EXISTS dba.backup_retention_policy (
    policy_id SERIAL PRIMARY KEY,
    backup_type VARCHAR(50) NOT NULL,
    retention_days INTEGER NOT NULL DEFAULT 7,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 设置保留周期
INSERT INTO dba.backup_retention_policy (backup_type, retention_days)
VALUES ('wal_archive', 7), ('full_backup', 30), ('incremental', 7)
ON CONFLICT (backup_type) DO UPDATE SET retention_days = EXCLUDED.retention_days, updated_at = CURRENT_TIMESTAMP;

-- 查询当前保留策略
SELECT * FROM dba.backup_retention_policy;

-- 建议：WAL归档保留至少覆盖最近两次全备的周期
-- 全量备份保留周期根据业务RPO/RTO要求设定
```

### 3.6 变更后验证

```sql
-- 验证归档模式
SHOW archive_mode;

-- 验证归档命令
SHOW archive_command;

-- 验证WAL级别
SHOW wal_level;

-- 验证配置重载
SELECT sys_reload_conf();

-- 验证WAL归档状态
SELECT archived_count, failed_count, last_archived_wal, last_archived_time
FROM sys_stat_archiver;

-- 验证定时任务
-- SELECT jobid, jobname, schedule, active FROM cron.job;

-- 验证保留策略
SELECT * FROM dba.backup_retention_policy;
```

---

## 四、维护窗口暂停备份

```sql
-- 临时暂停归档（维护窗口使用，谨慎操作）
-- ALTER SYSTEM SET archive_command = '/bin/true';
-- SELECT sys_reload_conf();

-- 恢复归档
-- ALTER SYSTEM SET archive_command = 'test ! -f /backup/wal/%f && cp %p /backup/wal/%f';
-- SELECT sys_reload_conf();

-- 检查当前归档进度
SELECT sys_current_wal_lsn(),
       sys_walfile_name(sys_current_wal_lsn()) AS current_wal_file;
```

---

## 五、兼容模式差异说明（Oracle模式 vs PG模式）

Kingbase支持Oracle兼容模式与PG原生模式两种运行模式，在备份配置查询与参数管理中SQL语法存在差异：

| 项目 | PG模式 | Oracle兼容模式 | 说明 |
|------|--------|---------------|------|
| 大小写折叠 | 标识符默认小写 | 标识符默认大写 | Oracle模式下配置表名/列名不区分大小写时默认大写，查询系统表需注意 |
| UPSERT语法 | INSERT ... ON CONFLICT | MERGE INTO 或 INSERT ... ON DUPLICATE KEY | Oracle模式需用MERGE替代ON CONFLICT |
| 行物理地址 | ctid | ROWID | Oracle模式使用ROWID伪列，PG模式使用ctid |
| 获取诊断信息 | GET DIAGNOSTICS | DBMS_OUTPUT或SQL%ROWCOUNT | Oracle模式可使用SQL%ROWCOUNT等隐式变量 |
| 空值排序 | NULLS LAST（默认） | NULLS FIRST（默认） | ORDER BY时空值位置不同 |
| 字符串拼接 | \|\| | CONCAT函数或\|\| | Oracle模式空字符串与NULL等价 |
| 分页语法 | LIMIT/OFFSET | ROWNUM 或 FETCH FIRST | Oracle模式支持ROWNUM伪列 |

**备份配置查询兼容性说明：
- `SHOW` 命令、`ALTER SYSTEM SET`、`sys_settings` 系统视图在两种模式下均兼容
- 备份保留策略表如使用 `ON CONFLICT`，在Oracle模式下需改用 `MERGE INTO` 语法
- 定时任务相关的 `cron.job` 表名在Oracle模式下可能为大写，查询时需注意
- 日期函数在Oracle模式下建议使用 `SYSDATE` 替代 `NOW()`，`INTERVAL` 语法也略有差异

**适配策略**：
- 执行备份配置SQL前先确认数据库兼容模式
- PG模式：使用 ON CONFLICT、ctid、GET DIAGNOSTICS、LIMIT/OFFSET
- Oracle模式：使用 MERGE INTO、ROWID、SQL%ROWCOUNT、ROWNUM/FETCH FIRST
- 大小写敏感问题：统一使用小写标识符加双引号或使用大写标识符
- 备份配置类操作（SHOW/ALTER SYSTEM）两种模式通用，主要注意保留策略表等业务表的DML语法差异

**兼容模式检测SQL**：
```sql
-- 查看Kingbase兼容模式
SELECT name, setting FROM sys_settings WHERE name = 'db_dialect';

-- 或通过版本信息判断
SELECT version();
```

---

## 六、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-auto-backup-switch:
- "自动备份" / "定时备份" / "备份策略"
- "归档模式" / "archive_mode"
- "开启备份" / "关闭备份" / "暂停备份"
- "备份周期" / "保留周期" / "备份保留"
- "WAL归档" / "archive_command"
```
