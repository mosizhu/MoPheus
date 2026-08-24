# OceanBase MySQL 租户备份执行 说明文档

## 能力简介
本技能为 OceanBase 4.x MySQL 租户提供备份执行能力，支持全量备份、增量备份、日志归档的开启与关闭操作。备份命令为异步执行，命令返回后需通过查询视图确认完成状态。仅适用于 MySQL 租户模式。

## 适用场景
- 手动执行 OceanBase MySQL 租户的全量/增量备份
- 开启或关闭日志归档
- 备份调度编排（在定时任务中执行备份命令）
- 业务变更前/后的应急备份
- 备份任务执行与状态跟踪

## 触发话术
- "帮我执行 OceanBase MySQL 租户的全量备份"
- "对 MySQL 租户做一次增量备份"
- "开启 MySQL 租户的日志归档"
- "关闭 MySQL 租户的日志归档"
- "执行全量备份，并跟踪备份状态"
- "OceanBase MySQL 租户手动备份怎么执行"
- "帮我执行应急备份"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 OceanBase 实例地址（host:port） |
| tenant_name | string | 是 | | 目标 MySQL 租户名 |
| backup_type | string | 是 | | 备份类型：full（全量备份）/ incremental（增量备份）/ archivelog（开启日志归档）/ noarchivelog（关闭日志归档） |
| description | string | 否 | | 备份描述信息（可选，便于识别备份集用途） |

## 输出示例

```
# OceanBase MySQL 租户备份执行报告

## 1. 租户信息
- 租户：ob_mysql_tenant（MySQL 模式）
- 执行时间：2026-08-20 14:00:00

## 2. 备份操作
- 备份类型：full（全量备份）
- 备份描述：手动应急备份-业务变更前
- 执行命令：ALTER SYSTEM BACKUP TENANT 'ob_mysql_tenant';

## 3. 执行结果
- 命令执行状态：提交成功
- 备份任务 ID：12345
- 备份集 ID：backup_set_20260820_001

## 4. 备份状态
- 当前状态：DOING（进行中）
- 输入数据量：256.32 GB
- 输出数据量：128.16 GB
- 压缩比：0.50

## 5. 后续操作建议
- 备份任务异步执行，建议通过以下 SQL 持续跟踪状态：
  SELECT * FROM oceanbase.CDB_OB_BACKUP_JOBS WHERE JOB_ID = 12345;
- 备份完成后，建议执行备份完整性校验
- 记录备份集 ID 用于后续恢复操作
```

## 安全边界
- 安全等级为 ddl（db-ops），执行备份 DDL 命令。
- 不执行备份恢复操作（ALTER SYSTEM RESTORE/RECOVER）、不清理备份数据（ALTER SYSTEM DELETE BACKUP）、不修改备份配置（ALTER SYSTEM SET backup_dest）。
- 备份命令为异步操作，命令返回成功仅表示任务已提交。

## 功能限制
- 不执行备份恢复操作
- 不清理备份数据
- 不修改备份目的地配置
- 增量备份依赖最近一次全量备份，若全量备份不存在则增量备份失败
- 日志归档依赖 backup_dest 和 log_archive_dest 已正确配置
- 不调用其它 Skill、不自动执行
- 仅适用于 OceanBase 4.x MySQL 租户，Oracle 租户请使用 `db-oceanbase-backup-oracle`

## 版本兼容性
- 目标端 OceanBase 4.x MySQL 模式
- 备份命令：`ALTER SYSTEM BACKUP TENANT` / `ALTER SYSTEM BACKUP INCREMENTAL TENANT` / `ALTER SYSTEM ARCHIVELOG` / `ALTER SYSTEM NOARCHIVELOG`
- 状态查询视图：`oceanbase.CDB_OB_BACKUP_JOBS` / `oceanbase.CDB_OB_BACKUP_SET_FILES` / `oceanbase.CDB_OB_ARCHIVE_LOG`
- 备份类型支持：全量备份（FULL）/ 增量备份（INCREMENTAL）/ 日志归档（ARCHIVELOG）

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x MySQL 租户，支持全量备份、增量备份、日志归档的开启/关闭执行与状态跟踪。