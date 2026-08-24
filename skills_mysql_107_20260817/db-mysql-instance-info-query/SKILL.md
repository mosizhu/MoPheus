---
name: "db-mysql-instance-info-query"
description: "MySQL实例基础信息与配置只读查询技能。核心能力：查询MySQL版本、编译选项、字符集、关键参数配置、数据库与表空间列表、运行状态，并提供升级前只读兼容性检查。适用场景：日常运维查询实例基础信息、版本确认、参数核对、升级前兼容性只读评估时触发。禁用场景：不执行任何参数修改（SET GLOBAL/SET PERSIST）、不执行实例启停、不执行版本升级、不执行安全基线检查（移交password-check/permission-scan/port-check），仅输出查询结果与建议命令，升级策略归db-mysql-version-upgrade-plan。"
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
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 实例信息与配置查询

本技能为只读查询技能，采集 MySQL 实例的基础运行信息（版本、编译选项、字符集、关键参数、库表列表、运行状态）并提供升级前只读兼容性检查。轻量化、通用化、不依赖其他 Skill，不执行任何写操作。

## 核心能力
- 只读采集与核对实例基础信息、配置与运行状态，输出升级前只读兼容性检查

## 适用场景
- 日常运维查询实例基础信息、版本确认、参数核对
- 升级前兼容性只读评估（具体升级策略与 runbook 归 db-mysql-version-upgrade-plan）

## 禁用场景 / 安全边界
- 不执行任何参数修改（SET GLOBAL/SET PERSIST）、不执行实例启停、不执行版本升级
- 不执行安全基线检查（空密码/匿名用户/远程 root/SSL 等移交 password-check、permission-scan、port-check）
- 不调用其他 Skill，低耦合、自包含；仅按需手动触发，仅输出查询结果与建议命令

## 一、推理框架：实例健康诊断链

```
用户描述实例异常
    |
    v
[步骤1] 识别版本与架构 → 判断是否为已知兼容性问题
    | 是 → 直接给出版本限制说明
    | 否 → 继续
    v
[步骤2] 采集核心参数 → 对比最佳实践基线
    | 异常 → 给出参数调优建议（仅建议，不执行）
    | 正常 → 继续
    v
[步骤3] 检查实例状态变量 → 判断运行时长/重启历史
    | 频繁重启 → 排查崩溃原因（见日志技能）
    | 正常 → 输出实例全景报告
```

## 二、配置现状核对（只读）与调整建议（仅输出命令，不执行）

> 以下为只读核查；如确需调整时区、wait_timeout、连接字符集等，相关 SET 命令以建议形式输出，由人工在维护窗口执行，本技能不执行任何修改。

### 2.1 配置现状只读核查

```sql
-- 查看当前时区
SELECT @@global.time_zone, @@session.time_zone;
-- 查看非核心参数
SHOW VARIABLES LIKE 'wait_timeout';
SHOW VARIABLES LIKE 'interactive_timeout';
-- 查看字符集
SHOW VARIABLES LIKE 'character_set%';
SHOW VARIABLES LIKE 'collation%';
```

### 2.2 调整建议命令（由人工执行，本技能不执行）

```sql
-- 时区调整（示例，需人工确认后执行）
-- SET PERSIST time_zone = '+08:00';
-- 非核心参数调整（示例）
-- SET PERSIST wait_timeout = 28800;
-- 连接字符集调整（仅连接层，不修改已有数据）
-- SET PERSIST character_set_client = 'utf8mb4';
-- SET PERSIST character_set_connection = 'utf8mb4';
```

### 2.3 人工执行后核验查询（只读）

```sql
SHOW VARIABLES LIKE 'time_zone';
SHOW VARIABLES LIKE 'wait_timeout';
SHOW VARIABLES LIKE 'character_set%';
SELECT 1;
```

## 三、版本与架构识别

### 3.1 版本查询

```sql
SELECT VERSION();
SHOW VARIABLES LIKE 'version%';
SHOW VARIABLES LIKE 'version_comment';
SHOW VARIABLES LIKE 'innodb_version';
SELECT
    @@version AS version,
    @@version_comment AS version_comment,
    @@innodb_version AS innodb_version;
```

### 3.2 架构与编译信息

```sql
SHOW VARIABLES LIKE 'character_set%';
SHOW VARIABLES LIKE 'collation%';
SHOW VARIABLES LIKE 'datadir';
SHOW VARIABLES LIKE 'socket';
SHOW VARIABLES LIKE 'port';
SHOW VARIABLES LIKE 'max_connections';
SHOW VARIABLES LIKE 'thread_cache_size';
SHOW VARIABLES LIKE 'max_user_connections';
```

### 3.3 版本兼容性推理

| 版本 | 已知限制 | 推荐操作 |
|------|---------|---------|
| MySQL 5.7 | 不支持窗口函数、CTE、函数索引、不可见索引、降序索引 | 评估升级至 8.0（策略归 db-mysql-version-upgrade-plan） |
| MySQL 8.0.12+ | 支持 INSTANT DDL 添加列 | 利用 INSTANT 减少锁时间 |
| MySQL 8.0.13+ | 支持函数索引 | 对表达式查询创建函数索引 |
| MySQL 8.0.16+ | 支持 CHECK 约束 | 利用 CHECK 约束替代触发器验证 |
| MySQL 8.0.19+ | 支持 EXPLAIN ANALYZE | 使用 ANALYZE 获取真实执行数据 |
| MySQL 8.0.22+ | SHOW SLAVE HOSTS 改名为 SHOW REPLICAS | 注意命令兼容性 |

## 四、配置参数管理

### 4.1 参数查询

```sql
SHOW VARIABLES;
SHOW VARIABLES LIKE 'innodb_buffer_pool_size';
SHOW VARIABLES LIKE 'max_connections';
SHOW GLOBAL VARIABLES LIKE 'max_connections';
SHOW SESSION VARIABLES LIKE 'max_connections';
SELECT * FROM performance_schema.global_status WHERE VARIABLE_NAME LIKE 'Threads%';
SELECT * FROM performance_schema.global_variables WHERE VARIABLE_NAME LIKE 'innodb%';
```

### 4.2 参数调优参考基线（仅建议）

| 参数 | 推荐值 | 判断逻辑 |
|------|--------|---------|
| innodb_buffer_pool_size | 物理内存的 50%-75% | 若<50% → 缓存不足；若>75% → 可能 OOM |
| max_connections | 业务预估+20% 缓冲 | 若经常满 → 考虑连接池优化 |
| innodb_log_file_size | 512MB-2GB | 若太小 → 检查点频繁；若太大 → 恢复慢 |
| innodb_flush_log_at_trx_commit | 生产=1，测试=2 | 1=安全但性能低；2=折中；0=高性能但不安全 |
| query_cache_type | MySQL 8.0 已移除 | 5.7 中建议 OFF，避免锁竞争 |
| tmp_table_size / max_heap_table_size | 16MB-64MB | 若频繁磁盘临时表 → 增大 |
| sort_buffer_size / read_buffer_size | 保持默认或微调 | 一般不推荐>1MB，每个连接独立分配 |
| join_buffer_size | 保持默认 | 过大浪费内存，建议通过索引优化 JOIN |

## 五、数据库管理

### 5.1 数据库列表与状态

```sql
SHOW DATABASES;
SELECT schema_name FROM information_schema.schemata;
SELECT
    table_schema,
    ROUND(SUM(data_length + index_length) / 1024 / 1024, 2) AS 'size_mb'
FROM information_schema.tables
GROUP BY table_schema
ORDER BY size_mb DESC;
SHOW CREATE DATABASE <database>;
```

## 六、升级前只读检查

> 本章节为升级前的只读兼容性检查；完整的升级策略、数据字典升级影响、回滚方案与执行 runbook 归 db-mysql-version-upgrade-plan 统一 owner。本技能仅做检查，不执行升级。

### 6.1 只读兼容性检查清单

```sql
-- 检查认证插件（8.0 默认 caching_sha2_password）
SELECT user, host, plugin FROM mysql.user;
-- 检查表兼容性（只读）
CHECK TABLE <table_name> FOR UPGRADE;
-- 查看已弃用特性相关
SHOW VARIABLES LIKE 'sql_mode';
SHOW VARIABLES LIKE 'validate_password%';
```

### 6.2 升级前评估结论（仅检查，不执行升级）

- 当前为 5.7 且目标为 8.0 时，核对以下兼容项：
  - 是否使用 mysql_native_password 认证插件
  - 是否使用 query_cache（8.0 已移除）
  - 是否存在 JSON 字段但使用旧语法
  - 是否使用已移除的 sql_mode 取值
  - 全部通过方可升级；存在兼容性问题须先修复
- 当前为 5.7 且目标仍为 5.7：建议升级到最新 5.7 补丁
- 当前已为 8.0 且仅做小版本升级：核对 release notes 中的不兼容变更
- 当前已为 8.0 且无版本变更需求：无需升级
- 详细升级路径、数据字典影响与回滚 runbook 见 db-mysql-version-upgrade-plan

## 七、实例状态全景

### 7.1 运行状态

```sql
SHOW STATUS LIKE 'Uptime';
SELECT NOW() - INTERVAL VARIABLE_VALUE SECOND AS start_time
FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Uptime';
SHOW STATUS LIKE 'Threads_%';
SHOW STATUS LIKE 'Connections';
SHOW STATUS LIKE 'Max_used_connections';
SHOW STATUS LIKE 'Innodb_%';
```

### 7.2 实例健康评分推理

| 指标 | 正常范围 | 异常判断 | 建议 |
|------|---------|---------|------|
| Uptime | > 7天 | < 1天 | 检查是否频繁重启 |
| Threads_connected/max_connections | < 80% | > 90% | 增加 max_connections 或优化连接池 |
| Max_used_connections | < max_connections | = max_connections | 曾达到上限，需关注 |
| Aborted_connects | 稳定 | 快速增长 | 检查认证失败/网络问题 |
| Aborted_clients | 稳定 | 快速增长 | 检查应用是否正确关闭连接 |

## 八、异常处理与边界
- 单条查询失败不影响整体，标记该维度异常后继续其余查询
- 实例连接失败整体返回明确的连接错误信息，不输出数据库原始异常堆栈
- 本技能为只读查询技能，不执行任何变更操作；参数调整仅以建议命令形式输出，由人工授权后执行
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用
