---
name: "db-mysql-config-simple-modify"
description: "MySQL常规非核心配置轻量修改技能（可控轻量变更）。核心能力：对运行动态参数执行单参数轻量修改（SET PERSIST即时生效），自动记录原值并生成回滚语句，内置参数安全校验（禁止修改核心破坏性参数）。适用场景：单个非核心参数临时调整（wait_timeout/max_connect_errors/tmp_table_size等）、会话级参数快速变更、无需负载画像的轻量参数修改。禁用场景：不修改需重启生效的静态参数（innodb_buffer_pool_size等）、不修改核心破坏性参数（sql_mode/字符集/数据目录）、不修改认证与安全配置（validate_password等）、不直接编辑my.cnf文件、不做负载画像调优（归db-mysql-config-tune）。"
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
  - name: "param_name"
    type: "string"
    required: true
    default: ""
    desc: "待修改的参数名（如 wait_timeout / max_connect_errors / tmp_table_size）"
  - name: "param_value"
    type: "string"
    required: true
    default: ""
    desc: "目标参数值（如 600 / 100000 / 67108864）"
  - name: "scope"
    type: "string"
    required: false
    default: "global"
    desc: "修改范围：global（全局持久化 SET PERSIST）/ session（仅当前会话 SET SESSION）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-28"
---

# MySQL 常规非核心配置轻量修改

> 单一职责：单参数动态轻量修改（SET PERSIST / SET SESSION），自动记录原值并生成回滚。内置参数安全校验，禁止修改核心破坏性参数。自包含、不依赖其他 Skill。

## 核心能力
- 对运行动态参数执行单参数轻量修改（SET PERSIST 全局持久化 / SET SESSION 会话级）
- 自动记录原值并生成回滚语句
- 内置参数安全校验白名单/黑名单机制

## 适用场景
- 单个非核心参数临时调整（如 wait_timeout 从 28800 调为 600）
- 重置 max_connect_errors 避免账号被锁定
- 临时调整 tmp_table_size / sort_buffer_size 优化大查询
- 会话级参数快速变更（不影响其他会话）

## 禁用场景 / 安全边界
- 不修改需重启生效的静态参数（innodb_buffer_pool_size / innodb_buffer_pool_instances 等）
- 不修改核心破坏性参数（sql_mode / character_set_server / collation_server / datadir / basedir）
- 不修改认证与安全配置（validate_password% / default_authentication_plugin）
- 不直接编辑 my.cnf 文件（仅通过 SET PERSIST 动态生效）
- 不做负载画像调优（多参数系统性调优归 db-mysql-config-tune）
- 所有变更操作可追溯、可审计，变更前记录原值以支持回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 参数安全校验

### 禁止修改的参数（黑名单）
| 参数 | 禁止原因 |
|------|---------|
| innodb_buffer_pool_size | 静态参数，需重启，归 config-tune |
| innodb_buffer_pool_instances | 静态参数，需重启 |
| innodb_flush_log_at_trx_commit | 核心持久化参数，影响数据安全 |
| sql_mode | 核心行为参数，影响SQL兼容性 |
| character_set_server | 核心字符集，影响数据存储 |
| collation_server | 核心排序规则 |
| datadir / basedir | 核心路径参数 |
| validate_password% | 安全配置，归安全类技能 |
| default_authentication_plugin | 认证配置 |
| log_bin | Binlog开关，归 binlog-manage |
| slow_query_log | 慢日志开关，归 slow-log-switch |
| general_log | 通用日志开关，归 log-level-adjust |
| time_zone | 时区参数，归 timezone-adjust |
| max_connections | 全局连接数，归 config-tune |
| max_user_connections | 用户连接数，归 connection-limit-modify |

### 允许修改的参数（白名单示例）
| 参数 | 说明 | 典型场景 |
|------|------|---------|
| wait_timeout | 空闲连接超时（秒） | 释放空闲连接 |
| interactive_timeout | 交互式连接超时（秒） | 调整交互超时 |
| max_connect_errors | 最大连接错误次数 | 重置被封锁的host |
| tmp_table_size | 内存临时表大小上限 | 优化大查询 |
| max_heap_table_size | MEMORY引擎表大小上限 | 配合tmp_table_size |
| sort_buffer_size | 排序缓冲区大小 | 优化ORDER BY |
| join_buffer_size | JOIN缓冲区大小 | 优化无索引JOIN |
| read_buffer_size | 顺序读缓冲区大小 | 优化全表扫描 |
| read_rnd_buffer_size | 随机读缓冲区大小 | 优化随机读取 |
| net_read_timeout / net_write_timeout | 网络超时 | 大结果集传输 |
| group_concat_max_len | GROUP_CONCAT最大长度 | 避免截断 |
| auto_increment_offset / auto_increment_increment | 自增步长/偏移 | 双主自增配置 |

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SHOW STATUS LIKE 'Uptime'` | Uptime > 0 |
| 参数是否在黑名单 | 校验 param_name 不在禁止列表 | 不在黑名单 |
| 当前值记录 | `SHOW VARIABLES LIKE '<param_name>'` | 记录原值用于回滚 |
| 参数是否为动态参数 | `SHOW VARIABLES LIKE '<param_name>'` 能查到 | 参数存在且可SET |
| 新值合法性 | 类型与范围校验 | 值合法 |

## 执行逻辑

### 全局持久化修改（scope=global）
```sql
-- 1. 记录原值
SHOW VARIABLES LIKE '<param_name>';
-- 2. 执行修改（SET PERSIST 持久化到 mysqld-auto.cnf）
SET PERSIST <param_name> = <param_value>;
-- 3. 验证
SHOW VARIABLES LIKE '<param_name>';
```
**回滚**: `SET PERSIST <param_name> = <原值>;`

### 会话级修改（scope=session）
```sql
-- 1. 记录原值
SELECT @@session.<param_name>;
-- 2. 执行修改（仅当前会话生效）
SET SESSION <param_name> = <param_value>;
-- 3. 验证
SELECT @@session.<param_name>;
```
**回滚**: `SET SESSION <param_name> = <原值>;`

## 变更后验证
```sql
-- 全局修改验证
SHOW GLOBAL VARIABLES LIKE '<param_name>';
-- 会话修改验证
SELECT @@session.<param_name>;
```

## 异常处理
- 参数在黑名单中时拒绝执行，返回拒绝原因和建议技能
- SET PERSIST 失败时返回结构化错误信息，不暴露原始报错栈
- 参数不存在时返回明确的参数名错误提示
- 已生效的参数按回滚方案恢复至变更前状态

## 输出格式
- 结构化输出：参数名 + 变更前值 + 变更后值 + 修改范围 + 验证结果 + 回滚命令
