---
name: "db-mysql-slow-log-switch"
description: "MySQL慢查询日志开关控制技能（可控轻量变更）。核心能力：开启/关闭慢查询日志（slow_query_log）、调整慢查询阈值（long_query_time）、设置日志输出方式（log_output FILE/TABLE/NONE）、查看当前慢日志配置状态。适用场景：性能问题排查时临时开启慢日志、调整慢查询阈值、切换日志输出方式、排查结束后关闭慢日志。禁用场景：不修改慢日志文件路径（slow_query_log_file）、不清理/删除已有慢日志文件、不调整其他日志参数（general_log/binlog）、不执行ANALYZE或索引变更；仅限慢查询日志相关参数的开关与阈值微调，变更前记录原值以支持回滚。"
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
    desc: "操作类型：on（开启慢日志）/ off（关闭慢日志）/ set_threshold（调整阈值）/ set_output（设置输出方式）/ show（查看当前配置）"
  - name: "long_query_time"
    type: "number"
    required: false
    default: 1
    desc: "慢查询阈值（秒），action=set_threshold时使用，默认1秒"
  - name: "log_output"
    type: "string"
    required: false
    default: "FILE"
    desc: "日志输出方式：FILE / TABLE / NONE，action=set_output时使用"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-28"
---

# MySQL 慢查询日志开关控制

> 单一职责：慢查询日志的开启/关闭、阈值调整、输出方式设置。可控轻量变更，全程记录原值以支持回滚。自包含、不依赖其他 Skill。

## 核心能力
- 开启/关闭慢查询日志（slow_query_log）
- 调整慢查询阈值（long_query_time）
- 设置日志输出方式（log_output: FILE/TABLE/NONE）
- 查看当前慢日志配置状态

## 适用场景
- 性能问题排查时临时开启慢日志采集
- 调整慢查询阈值以捕获不同级别的慢SQL
- 切换日志输出方式（FILE ↔ TABLE）
- 排查结束后关闭慢日志减少性能开销

## 禁用场景 / 安全边界
- 不修改慢日志文件路径（slow_query_log_file）
- 不清理/删除已有慢日志文件或表数据
- 不调整其他日志参数（general_log / binlog 配置）
- 不执行 ANALYZE TABLE 或索引变更操作
- 仅限慢查询日志相关参数的开关与阈值微调，变更前记录原值以支持回滚
- 所有变更操作可追溯、可审计，变更前记录原值以支持回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SHOW STATUS LIKE 'Uptime'` | Uptime > 0 |
| 当前配置记录 | `SHOW VARIABLES LIKE 'slow_query%'; SHOW VARIABLES LIKE 'long_query_time'; SHOW VARIABLES LIKE 'log_output';` | 记录原值用于回滚 |
| 磁盘空间（FILE模式） | OS检查slow_query_log_file所在分区 | 剩余空间 > 1GB |

## 执行逻辑

### 查看当前配置（action=show）
```sql
SHOW VARIABLES LIKE 'slow_query_log';
SHOW VARIABLES LIKE 'slow_query_log_file';
SHOW VARIABLES LIKE 'long_query_time';
SHOW VARIABLES LIKE 'log_output';
```

### 开启慢日志（action=on）
```sql
-- 记录原值
SHOW VARIABLES LIKE 'slow_query_log';
-- 开启
SET PERSIST slow_query_log = ON;
-- 验证
SHOW VARIABLES LIKE 'slow_query_log';
```
**回滚**: `SET PERSIST slow_query_log = <原值>;`

### 关闭慢日志（action=off）
```sql
-- 记录原值
SHOW VARIABLES LIKE 'slow_query_log';
-- 关闭
SET PERSIST slow_query_log = OFF;
-- 验证
SHOW VARIABLES LIKE 'slow_query_log';
```
**回滚**: `SET PERSIST slow_query_log = <原值>;`

### 调整慢查询阈值（action=set_threshold）
```sql
-- 记录原值
SHOW VARIABLES LIKE 'long_query_time';
-- 调整阈值（如设为0.5秒）
SET PERSIST long_query_time = 0.5;
-- 验证
SHOW VARIABLES LIKE 'long_query_time';
```
**回滚**: `SET PERSIST long_query_time = <原值>;`

### 设置日志输出方式（action=set_output）
```sql
-- 记录原值
SHOW VARIABLES LIKE 'log_output';
-- 设置输出方式（FILE / TABLE / NONE）
SET PERSIST log_output = 'TABLE';
-- 验证
SHOW VARIABLES LIKE 'log_output';
```
**回滚**: `SET PERSIST log_output = '<原值>';`

## 变更后验证
```sql
SHOW VARIABLES LIKE 'slow_query_log';
SHOW VARIABLES LIKE 'long_query_time';
SHOW VARIABLES LIKE 'log_output';
```

## 异常处理
- SET PERSIST 失败时返回结构化错误信息，不暴露原始报错栈
- 已生效的参数按回滚方案恢复至变更前状态
- 实例连接失败返回明确连接错误信息

## 输出格式
- 结构化输出：操作类型 + 变更前值 + 变更后值 + 验证结果 + 回滚命令
