---
name: "db-mysql-delayed-replica-plan"
description: "用于生成 MySQL 延迟从库（delayed replica）搭建方案与命令，配置 SOURCE_DELAY / MASTER_DELAY 使从库滞后主库指定秒数，作为误删/误改/误 DROP 等人为失误的快速回滚兜底。产出复制账号创建、CHANGE REPLICATION SOURCE ... SOURCE_DELAY=N、START REPLICA 等命令序列，以及误操作后从延迟从库提取数据的标准动作。适用场景：当用户需要搭建延迟复制从库以防御误操作、配置主从延迟窗口、规划误操作快速恢复时触发。禁用场景：本技能为方案/命令生成，严禁实际执行复制搭建、不修改线上实例配置、不启动复制线程、不创建真实账号，仅产出方案与命令步骤，不调用其他 Skill。"
version: "v1.0.0"
tags: "db-ops"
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
    desc: "延迟从库地址（host:port）"
  - name: "delay_seconds"
    type: "integer"
    required: false
    default: 3600
    desc: "延迟秒数（如 3600=滞后1小时，建议业务评估误操作发现窗口后设定）"
support_db: "mysql"
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 延迟从库搭建方案生成

> 本技能为 db-ops 类方案/预案技能（query 级），轻量化、通用化、不依赖其他 Skill，仅产出延迟从库搭建的命令与步骤，不直接执行。

## 核心能力
- 生成 MySQL 延迟从库搭建方案：配置 SOURCE_DELAY（MySQL 8.0）/ MASTER_DELAY（MySQL 5.7），使从库滞后主库 delay_seconds 秒后应用事务，产出复制账号创建、主从关联含延迟参数、启动复制命令序列，以及发生误操作后从延迟从库提取/恢复数据的标准动作。

## 适用场景
- 搭建延迟复制从库，防御误 DELETE / UPDATE / DROP 等人为失误，提供快速回滚兜底。
- 配置主从延迟窗口（误操作发现窗口）。
- 规划误操作后从延迟从库定点提取数据（不依赖 binlog 挖掘/PITR 的全量恢复，恢复更快）。

## 禁用场景 / 安全边界
- 不实际执行复制搭建、不创建真实复制账号、不启动复制线程。
- 不修改线上实例配置（不执行 SET / SET PERSIST / my.cnf 写入）。
- 不调用其他 Skill，仅按需手动触发，仅产出方案与命令。

## 执行逻辑（方案生成步骤）
1. 读取 source_host / replica_host / delay_seconds，确认延迟窗口（建议 >= 业务误操作平均发现时长）。
2. 生成前置检查清单（GTID 模式建议开启、binlog 开启、server_id 唯一、网络互通）。
3. 生成复制账号创建命令（主库侧，最小权限 REPLICATION SLAVE、REPLICATION CLIENT）。
4. 生成主从关联命令：含 SOURCE_DELAY=<delay_seconds>（8.0）/ MASTER_DELAY（5.7）。
5. 生成 START REPLICA 与验证命令（关注 SQL_Delay / SQL_Remaining_Delay）。
6. 生成误操作恢复标准动作（误删后从延迟从库取数），含关键边界。
7. 输出结构化方案与命令清单。

## 方案模板输出（命令仅生成，不执行）

### 前置检查
```sql
SHOW VARIABLES LIKE 'log_bin';          -- 主库需 ON
SHOW VARIABLES LIKE 'gtid_mode';        -- 建议 ON
SHOW VARIABLES LIKE 'server_id';        -- 从库唯一且非 0
```

### 复制账号创建（主库执行）
```sql
CREATE USER 'repl'@'<replica_ip>' IDENTIFIED BY '<strong_password>';
GRANT REPLICATION SLAVE, REPLICATION CLIENT ON *.* TO 'repl'@'<replica_ip>';
```

### 主从关联（从库执行，含延迟参数）
```sql
-- MySQL 8.0+：SOURCE_DELAY 指定滞后秒数
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='<source_host>',
  SOURCE_PORT=<source_port>,
  SOURCE_USER='repl',
  SOURCE_PASSWORD='<strong_password>',
  SOURCE_AUTO_POSITION=1,
  SOURCE_DELAY=<delay_seconds>;         -- 如 3600 表示滞后 1 小时

-- MySQL 5.7：MASTER_DELAY
-- CHANGE MASTER TO
--   MASTER_HOST='<source_host>', MASTER_PORT=<source_port>,
--   MASTER_USER='repl', MASTER_PASSWORD='<strong_password>',
--   MASTER_AUTO_POSITION=1, MASTER_DELAY=<delay_seconds>;
```

### 启动与验证（从库执行）
```sql
START REPLICA;
SHOW REPLICA STATUS\G
-- 关注：
--   SQL_Delay            = <delay_seconds>（配置滞后值）
--   SQL_Remaining_Delay  = 当前剩余滞后秒数（随追赶递减）
--   Seconds_Behind_Source = 含延迟的综合滞后
```

### 误操作后从延迟从库恢复（标准动作）
```sql
-- 1) 发现误操作后，立即在延迟从库停止复制，冻结在误操作之前的状态
STOP REPLICA;
-- 2) 确认延迟从库已应用数据的时间点早于误操作发生时间（SQL_Remaining_Delay 反映滞后）
-- 3) 从延迟从库导出需恢复的对象（示例：单表）
--    mysqldump -h <replica_host> <db> <table> > /tmp/recover.sql
-- 4) 将导出数据导入主库（或临时实例校验后回写），完成补救
--    mysql -h <source_host> <db> < /tmp/recover.sql
-- 5) 补救完成后，恢复延迟复制
START REPLICA;
```
> 说明：若误操作事务已进入延迟窗口并已应用，需改用 GTID 注入跳过坏事务或走 PITR（执行方案由 PITR 专项技能负责）；延迟从库主要覆盖「滞后窗口内、尚未应用」的误操作场景。

## 关键边界
- 延迟从库是**缓解手段而非备份替代**：它无法防御主库物理损坏、binlog 丢失、或从库自身故障；必须与传统备份 + PITR 共同构成纵深防御。
- 延迟仅作用于 SQL 线程应用阶段，IO 线程仍实时拉取；因此延迟从库占用与主库近似的 binlog 空间。
- DDL（如 DROP TABLE）同样会被延迟；若误操作是 DROP，需在延迟窗口内 STOP REPLICA 以保住表结构。
- delay_seconds 过小则兜底窗口短、过大则恢复时效差，需按业务误操作平均发现时长权衡（常见 1h~6h）。

## 异常处理
- delay_seconds 缺失：默认 3600（1 小时），并提示按业务发现窗口评估调整。
- 版本不确定：8.0 用 SOURCE_DELAY，5.7 用 MASTER_DELAY，同时给出两种语法并标注。
- 误操作已超出延迟窗口：提示延迟从库已追平坏事务，转 PITR 时间恢复方案（由 PITR 专项技能负责；本技能不调用其他 Skill）。

## 输出格式
结构化方案文档，包含：前置检查清单、复制账号命令、主从关联（含延迟参数）命令、启动与验证命令、误操作恢复标准动作、关键边界与回退提示（如需撤销：`STOP REPLICA;` + `RESET REPLICA;`）。
