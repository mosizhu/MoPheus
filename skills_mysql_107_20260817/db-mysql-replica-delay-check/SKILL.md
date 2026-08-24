---
name: "db-mysql-replica-delay-check"
description: "用于查询 MySQL 主从复制的运行状态与复制延迟，覆盖复制通道 IO/SQL 线程状态、Seconds_Behind_Source 延迟、GTID 已执行与已接收位置、半同步复制状态、多源复制通道，以及 replica_net_timeout 网络超时参数查询（本参数为本技能唯一 owner）。适用场景：当用户询问从库复制是否延迟、复制线程是否正常、GTID 是否追平或需要排查复制中断根因时触发。禁用场景：本技能为只读查询，严禁执行主从切换、修改复制参数、执行 START/STOP REPLICA 或 CHANGE REPLICATION SOURCE 等写操作，仅输出查询结果，不调用其他 Skill。"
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
  - name: "channel_name"
    type: "string"
    required: false
    default: ""
    desc: "复制通道名（可选，多源复制时使用）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 主从复制延迟查询

> 本技能为复制通道级延迟/线程/参数只读查询，轻量化、通用化、不依赖其他 Skill，仅产出查询结果。replica_net_timeout 参数查询为本技能唯一职责归属（唯一 owner）。

## 核心能力
- 查询 MySQL 主从复制通道级运行状态：IO/SQL 线程、Seconds_Behind_Source 延迟、GTID 位置、半同步状态、多源通道，以及 replica_net_timeout 网络超时参数。

## 适用场景
- 主从复制延迟监控与排查。
- 复制线程（IO/SQL）是否正常运行检查。
- GTID 已执行/已接收位置是否追平核对。
- 半同步复制状态、多源复制通道状态查询。
- replica_net_timeout 网络超时参数查询（本技能唯一 owner）。

## 禁用场景 / 安全边界
- 不执行主从切换、不启动/停止复制线程（START/STOP REPLICA）。
- 不修改复制参数（含 replica_net_timeout、并行复制参数等）。
- 不执行 CHANGE REPLICATION SOURCE 等写操作。
- 不调用其他 Skill，仅按需手动触发，仅做只读查询。

## 执行逻辑（只读查询步骤）
1. 根据 channel_name 确定单通道或多源通道查询范围。
2. 执行复制状态与线程查询，采集 IO/SQL 线程、延迟、GTID 位置。
3. 按需采集半同步状态与 replica_net_timeout 参数。
4. 对延迟、线程、GTID 差距做判定，输出结构化结果。

## 一、复制延迟与线程状态查询
```sql
-- 查看复制线程状态、延迟与 GTID 位置（多源通道加 FOR CHANNEL 'channel_name'）
SHOW REPLICA STATUS\G

-- 关键字段说明：
--   Replica_IO_Running / Replica_SQL_Running：线程是否运行
--   Seconds_Behind_Source：复制延迟秒数
--   Retrieved_Gtid_Set / Executed_Gtid_Set：已接收/已执行 GTID
--   Last_IO_Error / Last_SQL_Error：复制中断原因
```

## 二、GTID 与复制性能查询
```sql
-- 查看复制连接状态
SELECT * FROM performance_schema.replication_connection_status;

-- 查看应用器状态
SELECT * FROM performance_schema.replication_applier_status;

-- 查看多源复制各通道状态
SELECT CHANNEL_NAME, SERVICE_STATE, LAST_SEEN_TRANSACTION
FROM performance_schema.replication_connection_status;
```

## 三、半同步复制状态查询
```sql
-- 查看半同步复制开关与状态
SHOW VARIABLES LIKE 'rpl_semi_sync%';
SHOW STATUS LIKE 'Rpl_semi_sync%';
```

## 四、replica_net_timeout 参数查询（本技能唯一 owner）
```sql
-- 查询复制网络超时参数（主从心跳/断连判定，唯一归属本技能）
SHOW VARIABLES LIKE 'replica_net_timeout';   -- MySQL 8.0+
SHOW VARIABLES LIKE 'slave_net_timeout';     -- MySQL 5.7 兼容
```

## 异常处理
- 实例不可达：返回「无法连接 instance_host」友好提示，不暴露原始报错栈。
- 复制线程异常（非 Running）：在输出中标注 Last_IO_Error/Last_SQL_Error，不自动修复。
- 多源通道未指定：列出全部通道状态，提示可指定 channel_name 精确查询。

## 输出格式
结构化、可解析、可渲染的状态结果，示例：
```
[复制通道] 默认通道
  - IO线程: Running
  - SQL线程: Running
  - 复制延迟: 0秒
  - GTID已执行: 3e11ea47-1234-11ee-a1b2-000123456789:1-10005
  - GTID已接收: 3e11ea47-1234-11ee-a1b2-000123456789:1-10005
  - 半同步复制: 已启用
  - replica_net_timeout: 60
```
