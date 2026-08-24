---
name: "db-mysql-replication-setup-plan"
description: "用于生成 MySQL 主从复制搭建方案与命令，支持异步复制与半同步复制两种模式，产出复制账号创建、CHANGE REPLICATION SOURCE（8.0）/CHANGE MASTER TO（5.7）以及 START REPLICA 等命令序列。适用场景：当用户需要在主库与从库之间搭建主从复制、选择异步或半同步、生成标准化部署命令时触发。禁用场景：本技能为方案/命令生成，严禁实际执行复制搭建、不修改线上实例配置、不启动复制线程、不创建真实账号，仅产出方案与命令步骤，不调用其他 Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "source_host"
    type: "string"
    required: true
    default: ""
    desc: "主库地址（host:port）"
  - name: "replica_host"
    type: "string"
    required: true
    default: ""
    desc: "从库地址（host:port）"
  - name: "semi_sync"
    type: "boolean"
    required: false
    default: false
    desc: "是否启用半同步复制（true=半同步，false=异步）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 主从复制搭建方案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出复制搭建的命令与步骤，不直接执行。

## 核心能力
- 生成 MySQL 主从复制（异步 / 半同步）搭建方案：复制账号创建命令、CHANGE REPLICATION SOURCE 主从关联命令、START REPLICA 启动命令及前置检查清单。

## 适用场景
- 规划在主库与从库之间搭建主从复制。
- 选择异步或半同步复制模式并生成标准化命令。
- 产出可审计、可回退的复制部署步骤。

## 禁用场景 / 安全边界
- 不实际执行复制搭建、不创建真实复制账号、不启动复制线程。
- 不修改线上实例配置（不执行 SET / SET PERSIST / my.cnf 写入）。
- 不调用其他 Skill，仅按需手动触发，仅产出方案与命令。

## 执行逻辑（方案生成步骤）
1. 读取 source_host / replica_host / semi_sync 入参，确认复制模式。
2. 生成前置检查清单（主库 binlog 开启、server_id 唯一、网络连通、GTID 模式确认）。
3. 生成复制账号创建命令（含最小权限 REPLICATION SLAVE、REPLICATION CLIENT）。
4. 生成主从关联命令：MySQL 8.0 用 CHANGE REPLICATION SOURCE，5.7 用 CHANGE MASTER TO；含半同步插件安装与主从双端参数（如启用）。
5. 生成 START REPLICA 与验证命令序列。
6. 输出结构化方案与命令清单。

## 方案模板输出（命令仅生成，不执行）

### 前置检查
```sql
-- 主库：确认 binlog 与 server_id
SHOW VARIABLES LIKE 'log_bin';
SHOW VARIABLES LIKE 'server_id';
SHOW VARIABLES LIKE 'gtid_mode';
-- 从库：确认 server_id 唯一且非 0
SHOW VARIABLES LIKE 'server_id';
```

### 复制账号创建（主库执行）
```sql
CREATE USER 'repl'@'<replica_ip>' IDENTIFIED BY '<strong_password>';
GRANT REPLICATION SLAVE, REPLICATION CLIENT ON *.* TO 'repl'@'<replica_ip>';
```

### 主从关联（从库执行）
```sql
-- MySQL 8.0+
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='<source_host>',
  SOURCE_PORT=<source_port>,
  SOURCE_USER='repl',
  SOURCE_PASSWORD='<strong_password>',
  SOURCE_AUTO_POSITION=1;   -- GTID 模式

-- MySQL 5.7
-- CHANGE MASTER TO
--   MASTER_HOST='<source_host>', MASTER_PORT=<source_port>,
--   MASTER_USER='repl', MASTER_PASSWORD='<strong_password>',
--   MASTER_AUTO_POSITION=1;
```

### 半同步复制（semi_sync=true 时）
```sql
-- 主库安装半同步主端插件
INSTALL PLUGIN rpl_semi_sync_master SONAME 'semisync_master.so';
SET GLOBAL rpl_semi_sync_master_enabled = 1;
-- 从库安装半同步从端插件
INSTALL PLUGIN rpl_semi_sync_replica SONAME 'semisync_replica.so';
SET GLOBAL rpl_semi_sync_replica_enabled = 1;
```

### 启动与验证（从库执行）
```sql
START REPLICA;
SHOW REPLICA STATUS\G   -- 关注 Replica_IO_Running / Replica_SQL_Running = Yes
```

## 异常处理
- 入参缺失（source_host/replica_host 为空）：提示补全必填项，不生成命令。
- 版本不确定（8.0 vs 5.7）：同时给出两种语法并标注适用版本，不自动判定。

## 输出格式
结构化方案文档，包含：前置检查清单、复制账号命令、主从关联命令、半同步配置（按需）、启动与验证命令、回退提示（如需撤销：`STOP REPLICA;` + `RESET REPLICA;`）。
