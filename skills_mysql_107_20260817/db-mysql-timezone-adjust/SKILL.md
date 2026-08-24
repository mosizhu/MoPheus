---
name: "db-mysql-timezone-adjust"
description: "MySQL时区标准化调整技能（可控轻量变更）。核心能力：查看当前时区配置（global/session/timezone）、调整全局时区（global_time_zone）、调整会话时区（session_time_zone）、设置默认时区（default_time_zone）。适用场景：业务跨时区部署时统一时区、修复时区不一致导致的时间查询偏差、数据库迁移后时区对齐。禁用场景：不修改系统时区（OS timezone）、不修改binlog时区相关参数（binlog_expire_logs_seconds按时间计算的参数不受影响）、不执行数据时间字段批量转换（DATETIME/TIMESTAMP值变更需业务侧处理）；仅限MySQL时区参数调整，变更前记录原值以支持回滚。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "action"
    type: "string"
    required: true
    default: ""
    desc: "操作类型：show（查看当前时区）/ set_global（设置全局时区）/ set_session（设置会话时区）/ set_default（设置默认时区持久化）"
  - name: "timezone"
    type: "string"
    required: false
    default: "+08:00"
    desc: "目标时区值，如 +08:00 / UTC / SYSTEM / Asia/Shanghai（需OS已安装tzdata）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-28"
---

# MySQL 时区标准化调整

> 单一职责：MySQL时区参数查看与调整（全局/会话/默认时区）。可控轻量变更，全程记录原值以支持回滚。自包含、不依赖其他 Skill。

## 核心能力
- 查看当前时区配置（global_time_zone / session_time_zone / system_time_zone）
- 调整全局时区（SET GLOBAL time_zone）
- 调整会话时区（SET SESSION time_zone）
- 设置默认时区持久化（SET PERSIST time_zone）

## 适用场景
- 业务跨时区部署时统一数据库时区
- 修复时区不一致导致的时间查询偏差
- 数据库迁移后时区对齐
- 从 SYSTEM 时区切换为显式时区以避免OS层影响

## 禁用场景 / 安全边界
- 不修改操作系统时区（OS timezone）
- 不执行数据时间字段的批量转换（DATETIME/TIMESTAMP 值变更需业务侧处理）
- 不调整 binlog 时区相关参数
- 仅限 MySQL 时区参数调整，变更前记录原值以支持回滚
- 所有变更操作可追溯、可审计，变更前记录原值以支持回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SHOW STATUS LIKE 'Uptime'` | Uptime > 0 |
| 当前时区记录 | `SELECT @@global.time_zone, @@session.time_zone, @@system_time_zone;` | 记录原值用于回滚 |
| 时区数据可用性（命名时区） | `SELECT COUNT(*) FROM mysql.time_zone_name;` | 如使用命名时区（如Asia/Shanghai），需 > 0；偏移量时区（如+08:00）无需此检查 |
| 业务影响评估 | 确认是否在维护窗口 | TIMESTAMP字段显示会即时变化，需业务确认 |

## 执行逻辑

### 查看当前时区配置（action=show）
```sql
-- 查看全局、会话、系统时区
SELECT @@global.time_zone AS global_tz,
       @@session.time_zone AS session_tz,
       @@system_time_zone AS system_tz;
-- 查看当前时间
SELECT NOW() AS db_now, UTC_TIMESTAMP() AS utc_now;
```

### 设置全局时区（action=set_global）
```sql
-- 记录原值
SELECT @@global.time_zone;
-- 设置全局时区（如 +08:00）
SET GLOBAL time_zone = '+08:00';
-- 验证
SELECT @@global.time_zone;
```
**回滚**: `SET GLOBAL time_zone = '<原值>';`

### 设置会话时区（action=set_session）
```sql
-- 记录原值
SELECT @@session.time_zone;
-- 设置当前会话时区
SET SESSION time_zone = '+08:00';
-- 验证
SELECT @@session.time_zone, NOW();
```
**回滚**: `SET SESSION time_zone = '<原值>';`

### 设置默认时区持久化（action=set_default）
```sql
-- 记录原值
SELECT @@global.time_zone;
-- 持久化默认时区（重启后仍生效）
SET PERSIST time_zone = '+08:00';
-- 验证
SELECT @@global.time_zone;
```
**回滚**: `SET PERSIST time_zone = '<原值>';`

## 变更后验证
```sql
SELECT @@global.time_zone AS global_tz,
       @@session.time_zone AS session_tz,
       @@system_time_zone AS system_tz;
SELECT NOW() AS db_now, UTC_TIMESTAMP() AS utc_now;
```

## 时区参数说明

| 参数 | 说明 | 影响范围 |
|------|------|---------|
| SYSTEM | 使用OS系统时区（默认） | 依赖OS timezone配置 |
| +08:00 | UTC偏移量 | 不依赖tzdata，通用 |
| Asia/Shanghai | 命名时区 | 需OS安装tzdata，支持夏令时 |
| UTC | 协调世界时 | 跨时区系统推荐 |

## 异常处理
- SET PERSIST / SET GLOBAL 失败时返回结构化错误信息，不暴露原始报错栈
- 已生效的参数按回滚方案恢复至变更前状态
- 命名时区不可用时提示需安装tzdata：`mysql_tzinfo_to_sql /usr/share/zoneinfo | mysql -u root -p mysql`
- 实例连接失败返回明确连接错误信息

## 输出格式
- 结构化输出：操作类型 + 变更前值 + 变更后值 + 验证结果 + 回滚命令
