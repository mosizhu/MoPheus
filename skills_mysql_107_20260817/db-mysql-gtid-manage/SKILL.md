---
name: "db-mysql-gtid-manage"
description: "MySQL GTID管理与故障排查技能（可控轻量变更）。核心能力：GTID状态查询、errant GTID检测与修复、GTID间隙处理、GTIDpurge操作、基于GTID的复制管理、GTID跳过事务方案。适用场景：GTID复制故障排查、errant事务修复、GTID间隙填补、主从切换后GTID不一致处理。禁用场景：不跳过未知事务、不修改GTID_MODE、不执行DROP DATABASE、变更前必须确认备份。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "action"
    type: "string"
    required: true
    default: ""
    desc: "操作类型：status/errant_check/errant_fix/gap_check/purge/skip/setup"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL GTID 管理与故障排查

> 管理MySQL GTID复制生命周期，检测与修复errant GTID，处理GTID间隙，提供基于GTID的复制管理方案。

## 核心能力
- GTID状态查询（已执行/已接收/已purge的GTID集合）
- Errant GTID检测与修复（识别主库不存在的GTID并修复）
- GTID间隙处理（gap检测与填补方案）
- GTID purge操作（清理已不需要的GTID）
- 基于GTID的复制搭建与管理
- GTID跳过事务方案（指定事务跳过）

## 适用场景
- GTID复制故障排查（IO/SQL线程报错）
- Errant事务检测与修复（主从GTID不一致）
- GTID间隙填补（复制中断后恢复）
- 主从切换后GTID不一致处理
- 基于GTID的复制搭建

## 禁用场景 / 安全边界
- 不跳过未知事务（仅跳过已确认可跳过的事务）
- 不修改GTID_MODE（ON/OFF切换需维护窗口）
- 不执行DROP DATABASE
- 变更前必须确认备份完整
- errant GTID修复需DBA确认业务影响

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| GTID模式 | `SELECT @@GLOBAL.gtid_mode;` | ON |
| 只读状态 | `SELECT @@GLOBAL.read_only;` | 确认是否备库 |
| 复制状态 | `SHOW REPLICA STATUS\G` | 确认IO/SQL线程状态 |
| GTID已执行集 | `SELECT @@GLOBAL.gtid_executed;` | 记录当前GTID集合 |
| 备份确认 | 确认最近的备份可用 | 变更前必须有可恢复备份 |

## 操作命令

### 1. GTID状态查询（status）
```sql
-- 当前实例GTID执行状态
SELECT @@GLOBAL.gtid_mode,
       @@GLOBAL.enforce_gtid_consistency,
       @@GLOBAL.gtid_executed AS gtid_executed,
       @@GLOBAL.gtid_purged AS gtid_purged;

-- 复制GTID状态（备库）
SHOW REPLICA STATUS\G
-- 重点关注：
-- Retrieved_Gtid_Set: 已从主库接收的GTID集合
-- Executed_Gtid_Set: 已执行的GTID集合
-- Auto_Position: 是否使用GTID自动定位
-- Last_Error: 最近的复制错误

-- GTID执行差异分析
SELECT @@GLOBAL.gtid_executed AS replica_executed,
       source_gtid AS source_executed
FROM (
  SELECT VARIABLE_VALUE AS source_gtid
  FROM performance_schema.global_variables
  WHERE VARIABLE_NAME = 'gtid_executed'
) t;

-- 查看GTID子集关系
-- Retrieved_Gtid_Set ⊇ Executed_Gtid_Set
-- 如果Retrieved < Executed说明有本地errant事务
```

### 2. Errant GTID检测（errant_check）
```sql
-- 步骤1：获取备库已执行的GTID集合
-- 在备库执行：
SHOW REPLICA STATUS\G
-- 记录 Executed_Gtid_Set

-- 步骤2：获取主库已执行的GTID集合
-- 在主库执行：
SELECT @@GLOBAL.gtid_executed;

-- 步骤3：比对差异
-- 备库有但主库没有的GTID = errant GTID
-- 可使用 mysql.gtid_executed 表查询详细事务

-- 在备库查询errant事务详情
SELECT * FROM mysql.gtid_executed
WHERE source_id NOT IN (
  -- 主库的server_uuid
  SELECT VARIABLE_VALUE 
  FROM performance_schema.global_variables 
  WHERE VARIABLE_NAME = 'server_uuid'
)
ORDER BY interval_start;

-- 通过gtid_executed表分析每个source的事务范围
SELECT source_id,
       MIN(uuid) AS min_uuid,
       MAX(uuid) AS max_uuid,
       COUNT(*) AS interval_count,
       SUM(interval_end - interval_start + 1) AS approx_trx_count
FROM (
  SELECT source_id,
         CAST(uuid AS BINARY(16)) AS uuid,
         interval_start,
         interval_end
  FROM mysql.gtid_executed
) t
GROUP BY source_id;
```

### 3. Errant GTID修复（errant_fix）
```sql
-- 方案A：通过注入空事务跳过errant GTID（适用于少量errant事务）
-- 注意：仅适用于确认该事务可以安全跳过的场景

-- 步骤1：停止复制
STOP REPLICA;

-- 步骤2：注入空事务（将errant GTID标记为已执行）
SET GTID_NEXT = 'source_uuid:transaction_id';
BEGIN; COMMIT;
SET GTID_NEXT = 'AUTOMATIC';

-- 步骤3：重启复制
START REPLICA;

-- 步骤4：验证
SHOW REPLICA STATUS\G
-- 确认Retrieved_Gtid_Set和Executed_Gtid_Set是否对齐
```
**回滚**: 无法直接回滚空事务注入，需通过备份恢复重新搭建复制

```sql
-- 方案B：通过备份重建备库（适用于大量errant事务）
-- 步骤1：使用主库最新备份恢复备库
-- 步骤2：配置GTID复制
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='<master_host>',
  SOURCE_PORT=3306,
  SOURCE_USER='repl',
  SOURCE_PASSWORD='<password>',
  SOURCE_AUTO_POSITION=1;
START REPLICA;
```

### 4. GTID间隙检测与处理（gap_check）
```sql
-- 检测GTID序列中的间隙
-- 在备库执行，分析gtid_executed表
SELECT source_id,
       interval_start,
       interval_end,
       interval_end - interval_start + 1 AS trx_in_interval
FROM mysql.gtid_executed
WHERE source_id = (SELECT VARIABLE_VALUE FROM performance_schema.global_variables 
                   WHERE VARIABLE_NAME = 'server_uuid')
ORDER BY interval_start;

-- 检测复制错误中的GTID间隙
SHOW REPLICA STATUS\G
-- 如果Last_SQL_Error包含类似：
-- "Could not execute ... transaction ... on ... The Coordinator logged an 
--  error in FILE_READ_LOG_EVENT"
-- 可能存在GTID间隙

-- 修复方案：
-- 1. 如果间隙事务在主库binlog中存在：让复制自动追赶
-- 2. 如果间隙事务在主库binlog中已被purge：需要从备份恢复重建
-- 3. 如果确认间隙事务可以跳过：使用空事务注入

-- 检查主库binlog是否包含所需事务
-- 在主库执行：
SHOW BINARY LOGS;
-- 检查需要的binlog文件是否存在
```

### 5. GTID Purge操作（purge）
```sql
-- 前置检查：确认要purge的GTID确实不再需要
-- 1. 检查所有备库是否已执行这些GTID
-- 2. 确认没有需要基于这些GTID进行PITR的备份

-- 查看当前gtid_purged
SELECT @@GLOBAL.gtid_purged;

-- 查看gtid_executed与gtid_purged的关系
-- gtid_executed = gtid_purged + binlog中的GTID
SELECT @@GLOBAL.gtid_executed AS executed,
       @@GLOBAL.gtid_purged AS purged;

-- 执行purge（仅重置gtid_purged，不删除binlog）
-- 注意：此操作不可逆，仅在确认安全后执行
RESET MASTER;
-- 或更安全的方式：只重置gtid_purged
SET GLOBAL gtid_purged = '+<gtid_set_to_purge>';
```
**回滚**: gtid_purge操作不可逆，必须通过备份恢复

### 6. GTID跳过事务（skip）
```sql
-- 仅在确认事务可以安全跳过时使用
-- 步骤1：查看复制错误
SHOW REPLICA STATUS\G
-- 记录Last_SQL_Error中的GTID

-- 步骤2：停止复制
STOP REPLICA SQL_THREAD;

-- 步骤3：注入空事务跳过指定GTID
SET GTID_NEXT = '<source_uuid>:<transaction_id>';
BEGIN; COMMIT;
SET GTID_NEXT = 'AUTOMATIC';

-- 步骤4：重启SQL线程
START REPLICA SQL_THREAD;

-- 步骤5：验证复制正常
SHOW REPLICA STATUS\G
-- 确认Seconds_Behind_Source在追赶
```
**回滚**: 空事务注入不可回滚，需通过备份恢复重新搭建复制

### 7. 基于GTID的复制搭建（setup）
```sql
-- 前置条件：主备库均开启GTID
-- 在备库执行：

-- 方案A：全新备库（从备份恢复）
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='<master_host>',
  SOURCE_PORT=3306,
  SOURCE_USER='repl',
  SOURCE_PASSWORD='<password>',
  SOURCE_AUTO_POSITION=1,
  GET_SOURCE_PUBLIC_KEY=1;

START REPLICA;

-- 方案B：使用CLONE插件自动搭建（MySQL 8.0+）
INSTALL PLUGIN clone SONAME 'mysql_clone.so';
CLONE INSTANCE FROM 'repl'@'<master_host>':3306 IDENTIFIED BY '<password>';
-- 克隆完成后自动配置GTID复制
```

## 变更后验证
```sql
-- 验证复制状态
SHOW REPLICA STATUS\G
-- 重点检查：
-- Replica_IO_Running: Yes
-- Replica_SQL_Running: Yes
-- Retrieved_Gtid_Set 与 Executed_Gtid_Set 是否接近
-- Seconds_Behind_Source 是否在追赶

-- 验证GTID一致性
-- 主库：
SELECT @@GLOBAL.gtid_executed;
-- 备库的Executed_Gtid_Set应该是主库的子集

-- 验证数据一致性（可选）
-- 使用pt-table-checksum校验数据
```

## 异常处理
- `Errant GTID exists on replica`：使用errant_fix方案修复
- `Could not execute ... because ... has GTID_NEXT`：检查GTID一致性，可能需要空事务注入
- `The server is not configured as a replica`：检查是否需要重新CHANGE REPLICATION SOURCE
- `Auto-positioning is enabled but cannot be used`：检查主库binlog是否被purge
- `Access denied for user` when connecting to source：检查复制账号权限（REPLICATION SLAVE）
