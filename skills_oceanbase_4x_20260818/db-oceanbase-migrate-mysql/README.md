# OceanBase MySQL 租户迁移执行 说明文档

## 能力简介
本技能为 OceanBase 4.x MySQL 租户提供迁移执行能力，支持 OMS 迁移任务管理（创建/启动/停止/暂停/恢复）、全量迁移执行、增量同步监控、数据校验、迁移切换与回退操作。迁移为高危操作，执行前须通过预检校验与二次确认。仅适用于 MySQL 租户模式。

## 适用场景
- MySQL（RDS/自建/云上）迁移至 OceanBase MySQL 租户的迁移执行
- OMS 迁移链路操作（创建项目、启动任务、暂停/恢复、切换/回退）
- 迁移任务编排与自动化调度
- 迁移进度监控与状态跟踪
- 迁移异常处理（暂停、恢复、回退）

## 触发话术
- "帮我执行 MySQL 到 OceanBase MySQL 租户的迁移"
- "启动 OMS 全量迁移任务"
- "查看迁移进度"
- "启动增量同步"
- "执行迁移切换"
- "暂停迁移任务"
- "恢复迁移任务"
- "执行迁移回退"
- "OceanBase MySQL 迁移预检"
- "执行数据校验"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 OceanBase 实例地址（host:port） |
| tenant_name | string | 是 | | 目标 OceanBase MySQL 租户名 |
| source_host | string | 是 | | 源端 MySQL 实例地址（host:port） |
| source_db_name | string | 否 | | 源端待迁移数据库名（可选，不填则迁移所有业务库） |
| migration_tool | string | 否 | oms | 迁移工具选择：oms / obloader |
| operation_type | string | 是 | | 操作类型：precheck / full_migrate / incremental_sync / validate / cutover / rollback / status / pause / resume / stop |
| oms_endpoint | string | 否 | | OMS 服务地址（可选，使用 OMS 工具时必填） |
| migration_project_id | string | 否 | | OMS 迁移项目 ID（可选，已有迁移项目时指定） |
| table_filter | string | 否 | | 表过滤规则（可选，格式：db1.* 或 db1.table1,db2.table2） |
| parallel_threads | string | 否 | 4 | 全量迁移并行通道数（可选） |
| description | string | 否 | | 迁移操作描述信息（可选） |

## 输出示例

```
=== OceanBase MySQL 租户迁移执行报告 ===

## 1. 迁移概述
- 源端：Aliyun RDS MySQL 8.0.28 | rm-xxx.mysql.xxx.rds.aliyuncs.com:3306
- 目标端：OceanBase 4.3.2 MySQL 租户 ob_mysql_tenant
- 迁移工具：OMS
- 迁移项目 ID：proj_mysql_20260820_001
- 操作类型：full_migrate（全量迁移）
- 执行时间：2026-08-20 15:00:00

## 2. 迁移进度
- 当前阶段：全量迁移
- 进度：72.50%
- 全量迁移：87,000,000 行 / 185.60 GB，速率 52.30 MB/s
- 增量同步：未启动
- 数据校验：未启动

## 3. 迁移状态
- 全量迁移状态：RUNNING
- 增量同步状态：NOT_STARTED
- 数据校验状态：NOT_STARTED
- 切换状态：NOT_STARTED

## 4. 预检结果
| 检查项 | 状态 | 说明 |
|--------|------|------|
| 源端 binlog_format=ROW | pass | binlog_format=ROW |
| 源端 binlog_row_image=FULL | pass | binlog_row_image=FULL |
| 源端 log_bin=ON | pass | log_bin=ON |
| 源端账号权限 | pass | SELECT + REPLICATION 权限齐全 |
| 无主键表检查 | pass | 无主键表 0 张 |
| 目标端租户状态 | pass | 租户 NORMAL |
| 目标端磁盘空间 | pass | 可用 500GB > 需求 420GB |
| 网络连通性 | pass | 源端 → 目标端所有 OBServer 连通 |
| 迁移工具可用性 | pass | OMS 4.3.0 可用 |

## 5. 大表迁移进度
| 表名 | 数据量 | 进度 | 速率 | 预估剩余时间 |
|------|--------|------|------|-------------|
| orders | 80.00 GB | 65.00% | 48.00 MB/s | 15 分钟 |
| order_items | 45.00 GB | 80.00% | 55.00 MB/s | 8 分钟 |
| user_logs | 30.00 GB | 70.00% | 50.00 MB/s | 12 分钟 |
| products | 15.00 GB | 90.00% | 60.00 MB/s | 3 分钟 |

## 6. 异常/告警
无异常

## 7. 后续操作建议
- 全量迁移完成后启动全量数据校验
- 全量校验通过后启动增量同步
- 增量同步期间持续监控延迟
- 切换前确认增量延迟 < 5s 且最终校验通过
```

## 安全边界
- 本技能安全等级为 modify（高危），执行迁移任务管理命令，影响源端与目标端。
- 迁移操作对源端有读取负载，全量迁移期间可能影响源端性能。
- 切换操作不可逆，切换后数据流向变更，执行前须二次确认。
- 回退操作有数据丢失风险，回退前须确认反向同步数据完整性。
- 所有操作可追溯、可审计。
- 迁移命令为异步执行，需通过视图/OMS API 查询确认完成状态。

## 功能限制
- 不执行迁移方案设计与兼容性评估（请使用 `db-oceanbase-plan-migration-mysql`）
- 不执行备份恢复操作
- 不创建目标端数据库对象（由 OMS 自动完成）
- 不修改源端或目标端配置
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x MySQL 租户，Oracle 租户请使用 `db-oceanbase-migrate-oracle`

## 版本兼容性
- 支持源端 MySQL 5.7 / 8.0 迁移至 OceanBase 4.x MySQL 租户
- 目标端 OceanBase 4.x MySQL 模式
- 视图前缀：`oceanbase.`（如 `oceanbase.DBA_OB_TENANTS`、`oceanbase.GV$OB_UNITS`）
- 迁移工具：OMS 4.x / OBLoader 4.x
- 源端 binlog 要求：binlog_format=ROW、binlog_row_image=FULL、log_bin=ON
- MySQL 5.6 及以下版本不支持作为迁移源端

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x MySQL 租户，支持 OMS 迁移任务管理、全量迁移、增量同步、数据校验、切换与回退。