---
name: "db-mysql-log-audit-show"
description: "MySQL日志与审计查看技能（日志变更唯一入口）。核心能力：错误日志、慢查询日志、Binlog、通用查询日志、审计插件状态的配置查询与内容统计，以及日志轮转配置查询。适用场景：排查错误日志异常、分析慢查询配置与计数、查询Binlog列表与写入位置、查看通用/审计日志状态、检查日志轮转配置。禁用场景：不清理或轮转日志文件、不执行PURGE BINARY LOGS、不解析Binlog做数据恢复、不执行任何破坏性写操作。可控轻量变更（modify）：慢查询日志开关、通用查询日志开关、日志输出方式调整，均用SET PERSIST持久化并在开启前评估磁盘空间，可回滚。"
version: "v1.0.0"
tags: db-security
params:
  - name: instance_host
    type: string
    required: true
    default: ""
    desc: 目标 MySQL 实例地址（host:port）
  - name: instance_port
    type: integer
    required: false
    default: 3306
    desc: MySQL 实例端口
  - name: log_type
    type: string
    required: false
    default: ""
    desc: 日志类型：error/slow/binlog/general/audit（可选，为空则全量查看）
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 日志审计查看

> 单一职责：MySQL 各类日志与审计状态的查看与内容统计（错误/慢查询/Binlog/通用/审计）。本技能是"日志变更"的唯一入口，支持可控轻量变更（慢查询/通用日志开关、输出方式调整），其余仅只读查询。

## 核心能力
- 查询日志配置与计数，统计 Binlog 列表与写入位置，查看审计插件状态；支持日志开关轻量变更（可回滚）。

## 适用场景
- 错误日志排查、慢查询配置分析、Binlog 信息查询、通用/审计日志状态查看、日志轮转配置检查。

## 禁用场景 / 安全边界
- 不清理或轮转日志文件、不执行 PURGE BINARY LOGS、不解析 Binlog 做数据恢复。
- 变更仅限日志开关/输出方式，使用 SET PERSIST 持久化，开启前评估磁盘空间，可回滚。
- 不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化步骤）
1. 按 log_type 查询对应日志配置与计数。
2. （可选变更）按变更前检查清单执行日志开关/输出方式调整，验证后记录。
3. 结构化输出日志查看结果。

## 二、标准化轻量变更能力（日志变更唯一入口）

### 变更前安全检查清单
- [ ] 确认变更目标实例与日志类型，记录变更前 SHOW VARIABLES 当前值（用于回滚）。
- [ ] 开启 slow/general 日志前评估磁盘剩余空间（general_log 生产谨慎，IO 开销大）。
- [ ] 确认使用 SET PERSIST（持久化且可回退），禁止直接改配置文件。
- [ ] 变更后验证并通知业务侧可能产生的日志增长。

### 慢查询日志开关控制
```sql
SHOW VARIABLES LIKE 'slow_query_log';
SHOW VARIABLES LIKE 'long_query_time';
SET GLOBAL slow_query_log = 'ON';
SET PERSIST slow_query_log = 'ON';
SET GLOBAL long_query_time = 2.0;
SET PERSIST long_query_time = 2.0;
-- 验证
SHOW VARIABLES LIKE 'slow_query%';
-- 回滚
SET PERSIST slow_query_log = 'OFF';
```

### 通用查询日志开关控制
```sql
SHOW VARIABLES LIKE 'general_log';
SET GLOBAL general_log = 'ON';
SET PERSIST general_log = 'ON';
-- 关闭
SET PERSIST general_log = 'OFF';
-- 验证
SHOW VARIABLES LIKE 'general_log';
```

### 日志输出方式调整
```sql
SHOW VARIABLES LIKE 'log_output';
SET GLOBAL log_output = 'TABLE';
SET PERSIST log_output = 'TABLE';
-- 回滚
SET PERSIST log_output = 'FILE';
```

## 三、错误日志
```sql
SHOW VARIABLES LIKE 'log_error';
SHOW VARIABLES LIKE 'log_error_verbosity';
```

## 四、慢查询日志
```sql
SHOW VARIABLES LIKE 'slow_query_log%';
SHOW VARIABLES LIKE 'long_query_time';
SHOW VARIABLES LIKE 'log_queries_not_using_indexes';
SHOW GLOBAL STATUS LIKE 'Slow_queries';
SHOW VARIABLES LIKE 'slow_query_log_file';
```

## 五、Binlog
```sql
SHOW BINARY LOGS;
SHOW MASTER STATUS;
SHOW BINLOG EVENTS IN 'mysql-bin.000001' LIMIT 50;
SHOW VARIABLES LIKE 'expire_logs_days';
SHOW VARIABLES LIKE 'binlog_expire_logs_seconds';
```

## 六、通用查询日志
```sql
SHOW VARIABLES LIKE 'general_log%';
```

## 七、审计插件状态查询（接收自权限扫描的审计配置查看职责）
```sql
-- 审计插件状态（MySQL Enterprise Audit / MariaDB Audit Plugin）
SHOW PLUGINS WHERE NAME LIKE '%audit%';
-- 审计日志路径（插件相关系统变量，存在时查询）
SHOW VARIABLES LIKE 'audit_log%';
```

## 异常处理
- 查询或变更失败时捕获异常，提示检查实例连接与权限，不向上抛出原始堆栈；变更失败不部分提交，直接回滚到变更前值。

## 输出格式
- 结构化输出：日志配置状态 + 计数/列表 + （如变更）变更前后对照与回滚命令。
