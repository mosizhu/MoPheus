---
name: "db-mysql-multi-source-replica-plan"
description: "用于生成 MySQL 多源复制（multi-source replication）搭建方案与命令，将多个主库的数据经独立复制通道（CHANNEL）聚合到单个从库，产出各通道的复制账号创建、CHANGE REPLICATION SOURCE ... FOR CHANNEL、START REPLICA FOR CHANNEL 等命令序列与冲突规避要点。适用场景：当用户需要将多个主库（如分片、多业务库）汇聚到统一从库做报表/汇聚查询、选择多源复制并生成标准化部署命令时触发。禁用场景：本技能为方案/命令生成，严禁实际执行复制搭建、不修改线上实例配置、不启动复制线程、不创建真实账号，仅产出方案与命令步骤，不调用其他 Skill。"
version: "v1.0.0"
tags: "db-ops"
params:
  - name: "replica_host"
    type: "string"
    required: true
    default: ""
    desc: "汇聚从库地址（host:port）"
  - name: "source_list"
    type: "string"
    required: true
    default: ""
    desc: "主库地址列表，逗号分隔（如 10.0.1.1:3306,10.0.2.1:3306）"
  - name: "channel_prefix"
    type: "string"
    required: false
    default: "src"
    desc: "复制通道命名前缀（每个主库按序号生成通道名，如 src1/src2）"
support_db: "mysql"
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 多源复制搭建方案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出多源复制搭建的命令与步骤，不直接执行。

## 核心能力
- 生成 MySQL 多源复制搭建方案：为每个主库生成独立的复制通道（CHANNEL），产出复制账号创建、CHANGE REPLICATION SOURCE ... FOR CHANNEL 'ch'、START REPLICA FOR CHANNEL 'ch' 命令序列，以及多源聚合的冲突规避要点。

## 适用场景
- 将多个主库（分片、多业务库、多租户）汇聚到单个从库，统一做报表查询或数据汇聚。
- 选择多源复制拓扑并生成标准化部署命令。
- 产出可审计、可回退的多通道复制部署步骤。

## 禁用场景 / 安全边界
- 不实际执行复制搭建、不创建真实复制账号、不启动复制线程。
- 不修改线上实例配置（不执行 SET / SET PERSIST / my.cnf 写入）。
- 不调用其他 Skill，仅按需手动触发，仅产出方案与命令。

## 执行逻辑（方案生成步骤）
1. 读取 replica_host / source_list / channel_prefix，拆解主库清单并分配通道名（如 src1、src2）。
2. 生成前置检查清单（GTID 模式建议开启、各主库 server_id 唯一且非 0、binlog 开启、网络互通、复制账号就绪）。
3. 生成每个通道的复制账号创建命令（主库侧，最小权限 REPLICATION SLAVE、REPLICATION CLIENT）。
4. 生成每个通道的主从关联命令：MySQL 8.0 用 CHANGE REPLICATION SOURCE ... FOR CHANNEL，含 SOURCE_AUTO_POSITION=1。
5. 生成 START REPLICA FOR CHANNEL 与各通道验证命令（SHOW REPLICA STATUS FOR CHANNEL）。
6. 生成冲突规避要点（见下方：同源同名库表冲突、replicate_rewrite_db 重映射）。
7. 输出结构化方案与命令清单。

## 方案模板输出（命令仅生成，不执行）

### 前置检查
```sql
-- 汇聚从库：必须开启多源所需参数（GTID 模式推荐）
SHOW VARIABLES LIKE 'gtid_mode';        -- 建议 ON
SHOW VARIABLES LIKE 'server_id';        -- 唯一且非 0
SHOW VARIABLES LIKE 'log_bin';          -- 各主库均需 ON
-- 各主库：server_id 互不相同
SHOW VARIABLES LIKE 'server_id';
```

### 复制账号创建（每个主库各自执行）
```sql
CREATE USER 'repl'@'<replica_ip>' IDENTIFIED BY '<strong_password>';
GRANT REPLICATION SLAVE, REPLICATION CLIENT ON *.* TO 'repl'@'<replica_ip>';
```

### 各通道主从关联（汇聚从库执行，注意 FOR CHANNEL）
```sql
-- 通道 src1 指向主库1（MySQL 8.0+）
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='<source1_host>',
  SOURCE_PORT=<source1_port>,
  SOURCE_USER='repl',
  SOURCE_PASSWORD='<strong_password>',
  SOURCE_AUTO_POSITION=1
  FOR CHANNEL 'src1';

-- 通道 src2 指向主库2
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='<source2_host>',
  SOURCE_PORT=<source2_port>,
  SOURCE_USER='repl',
  SOURCE_PASSWORD='<strong_password>',
  SOURCE_AUTO_POSITION=1
  FOR CHANNEL 'src2';
```

### 启动与验证（按通道）
```sql
START REPLICA FOR CHANNEL 'src1';
START REPLICA FOR CHANNEL 'src2';
SHOW REPLICA STATUS FOR CHANNEL 'src1'\G   -- 关注 Replica_IO_Running / Replica_SQL_Running = Yes
SHOW REPLICA STATUS FOR CHANNEL 'src2'\G
```

### 冲突规避要点
- 多源复制要求各通道写入的库/表在汇聚从库内**不重叠**；若多主库含同名 schema（如均有 `orders`），后应用的事务会相互覆盖/报 1062/1032 冲突。
- 规避方式 1：规划阶段确保各主库服务不同 schema，天然隔离。
- 规避方式 2：使用 `CHANGE REPLICATION FILTER REPLICATE_REWRITE_DB = ('db','db_src1')` 将某通道的库名重映射，避免冲突（每条通道分别设置）。
- 规避方式 3：使用 `REPLICATE_DO_DB` 限定每通道仅复制指定库。
- 非 GTID 模式下多源复制需依赖 `REPLICATE_DO_DB` 等过滤避免 position 冲突，复杂且易错，**强烈建议开启 GTID 模式**。

## 异常处理
- source_list 缺失或格式错误（非 host:port 逗号分隔）：提示补全必填项，不生成命令。
- 仅 1 个主库：提示单通道等价于普通主从，可改用语义更贴切的复制搭建方案技能；本技能仍按单通道输出。
- 版本不确定（8.0 vs 5.7）：8.0 用 FOR CHANNEL 语法；5.7 用 CHANGE MASTER TO ... FOR CHANNEL 'ch' / START SLAVE FOR CHANNEL，并标注适用版本。

## 输出格式
结构化方案文档，包含：前置检查清单、各主库复制账号命令、各通道主从关联命令、按通道启动与验证命令、冲突规避建议、回退提示（如需撤销：`STOP REPLICA FOR CHANNEL 'ch';` + `RESET REPLICA FOR CHANNEL 'ch';`）。
