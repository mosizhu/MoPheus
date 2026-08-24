---
name: "db-mysql-log-level-adjust"
description: "MySQL日志级别动态微调技能（可控轻量变更）。核心能力：调整错误日志详细级别（log_error_verbosity）、开启/关闭通用查询日志（general_log）、设置general_log输出方式、查看当前日志级别配置。适用场景：排查问题时临时开启general_log、调整错误日志详细程度（1简要/2错误+警告/3全量）、排查后关闭general_log降低开销。禁用场景：不修改error_log文件路径（log_error）、不修改binlog相关配置、不清理/删除已有日志文件、不调整慢查询日志参数（归db-mysql-slow-log-switch）；仅限日志级别与general_log开关微调，变更前记录原值以支持回滚。"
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
    desc: "操作类型：set_verbosity（调整错误日志级别）/ general_on（开启通用日志）/ general_off（关闭通用日志）/ set_general_output（设置通用日志输出方式）/ show（查看当前配置）"
  - name: "log_error_verbosity"
    type: "integer"
    required: false
    default: 2
    desc: "错误日志详细级别：1=ERROR / 2=ERROR+WARNING / 3=ERROR+WARNING+INFO，action=set_verbosity时使用"
  - name: "general_log_output"
    type: "string"
    required: false
    default: "FILE"
    desc: "通用日志输出方式：FILE / TABLE / NONE，action=set_general_output时使用"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-28"
---

# MySQL 日志级别动态微调

> 单一职责：错误日志详细级别调整、通用查询日志开关控制。可控轻量变更，全程记录原值以支持回滚。自包含、不依赖其他 Skill。

## 核心能力
- 调整错误日志详细级别（log_error_verbosity: 1/2/3）
- 开启/关闭通用查询日志（general_log）
- 设置通用日志输出方式（log_output: FILE/TABLE/NONE）
- 查看当前日志级别配置

## 适用场景
- 排查问题时临时开启 general_log 捕获所有SQL
- 调整错误日志详细程度以获取更多/更少诊断信息
- 排查后关闭 general_log 降低性能开销
- 切换通用日志输出方式（FILE ↔ TABLE）

## 禁用场景 / 安全边界
- 不修改 error_log 文件路径（log_error）
- 不修改 binlog 相关配置（log_bin / binlog_format 等）
- 不清理/删除已有日志文件或表数据
- 不调整慢查询日志参数（slow_query_log / long_query_time 归 db-mysql-slow-log-switch）
- 仅限日志级别与 general_log 开关微调，变更前记录原值以支持回滚
- 所有变更操作可追溯、可审计，变更前记录原值以支持回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SHOW STATUS LIKE 'Uptime'` | Uptime > 0 |
| 当前配置记录 | `SHOW VARIABLES LIKE 'log_error_verbosity'; SHOW VARIABLES LIKE 'general_log%'; SHOW VARIABLES LIKE 'log_output';` | 记录原值用于回滚 |
| 磁盘空间（开启general_log时） | OS检查日志文件所在分区 | 剩余空间 > 2GB（general_log增长快） |

## 执行逻辑

### 查看当前配置（action=show）
```sql
SHOW VARIABLES LIKE 'log_error_verbosity';
SHOW VARIABLES LIKE 'general_log';
SHOW VARIABLES LIKE 'general_log_file';
SHOW VARIABLES LIKE 'log_output';
```

### 调整错误日志级别（action=set_verbosity）
```sql
-- 记录原值
SHOW VARIABLES LIKE 'log_error_verbosity';
-- 调整级别（1=ERROR / 2=ERROR+WARNING / 3=ERROR+WARNING+INFO）
SET PERSIST log_error_verbosity = 3;
-- 验证
SHOW VARIABLES LIKE 'log_error_verbosity';
```
**回滚**: `SET PERSIST log_error_verbosity = <原值>;`

### 开启通用查询日志（action=general_on）
```sql
-- 记录原值
SHOW VARIABLES LIKE 'general_log';
-- 开启
SET PERSIST general_log = ON;
-- 验证
SHOW VARIABLES LIKE 'general_log';
```
**回滚**: `SET PERSIST general_log = <原值>;`

### 关闭通用查询日志（action=general_off）
```sql
-- 记录原值
SHOW VARIABLES LIKE 'general_log';
-- 关闭
SET PERSIST general_log = OFF;
-- 验证
SHOW VARIABLES LIKE 'general_log';
```
**回滚**: `SET PERSIST general_log = <原值>;`

### 设置通用日志输出方式（action=set_general_output）
```sql
-- 记录原值
SHOW VARIABLES LIKE 'log_output';
-- 设置输出方式
SET PERSIST log_output = 'TABLE';
-- 验证
SHOW VARIABLES LIKE 'log_output';
```
**回滚**: `SET PERSIST log_output = '<原值>';`

## 变更后验证
```sql
SHOW VARIABLES LIKE 'log_error_verbosity';
SHOW VARIABLES LIKE 'general_log';
SHOW VARIABLES LIKE 'log_output';
```

## 异常处理
- SET PERSIST 失败时返回结构化错误信息，不暴露原始报错栈
- 已生效的参数按回滚方案恢复至变更前状态
- 实例连接失败返回明确连接错误信息

## 输出格式
- 结构化输出：操作类型 + 变更前值 + 变更后值 + 验证结果 + 回滚命令
