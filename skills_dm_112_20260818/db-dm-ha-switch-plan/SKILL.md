---


name: "db-dm-ha-switch-plan"
description: "达梦主备切换预案技能。核心能力：计划内switchover与故障failover预案，包含切换前检查（同步状态、数据一致性）、切换步骤（dmwatcher switch）、应用重连、回滚方案。适用场景：计划维护切换、故障应急切换、容灾演练。禁用场景：不实际执行切换操作、不修改集群配置、仅输出切换预案与步骤。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦数据库实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦 主备切换预案

生成达梦数据守护主备切换预案，覆盖计划内switchover与故障failover两种场景。

## 核心能力
- 计划内switchover预案生成
- 故障failover预案生成
- 切换前检查（同步状态、数据一致性）
- 切换步骤（dmwatcher switch）
- 应用重连方案与回滚

## 适用场景
- 计划维护切换
- 故障应急切换
- 容灾演练
- 主库升级前的切换

## 禁用场景
- 不实际执行切换操作
- 不修改集群配置
- 不操作VIP/路由/连接池
- 仅输出切换预案与步骤
- 自包含、单一职责

## 切换前检查

```sql
-- 检查主库状态与角色
SELECT NAME AS INSTANCE_NAME,
       STATUS,
       DATABASE_ROLE
  FROM V$INSTANCE;

-- 检查同步模式
SELECT PARA_VALUE AS DW_MODE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'DW_MODE';

-- 检查LSN一致性
SELECT CUR_LSN,
       FILE_LSN,
       FLUSH_LSN,
       CLSN AS CKPT_LSN
  FROM V$RLOG;

-- 检查归档同步状态
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN,
       (SELECT CUR_LSN FROM V$RLOG) - ARCH_FLUSH_LSN AS LSN_GAP
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');

-- 切换前检查项:
-- 1. ARCH_STATUS=ACTIVE
-- 2. LSN_GAP=0或极小（SYNC模式下）
-- 3. 备库STATUS=OPEN且DATABASE_ROLE=STANDBY
```

## 查询MAL链路与守护进程

```sql
-- 检查MAL链路
SELECT MAL_NAME,
       MAL_INST_NAME,
       MAL_HOST,
       MAL_PORT
  FROM V$DMMAL_INFO;

-- 检查守护进程状态
SELECT DW_NAME,
       DW_STATUS,
       DW_MODE
  FROM V$DMWATCHER;

-- 检查OGID一致性
SELECT PARA_VALUE AS OGUID
  FROM V$PARAMETER
 WHERE PARA_NAME = 'OGUID';
```

## 计划内Switchover步骤

```sql
-- 计划内Switchover（主备互换，数据零丢失）
-- 前提条件:
-- 1. 主备链路正常（ARCH_STATUS=ACTIVE）
-- 2. LSN差距为0或极小
-- 3. 守护进程DW_STATUS=OPEN
-- 4. 应用已停止写入或可容忍短暂中断

-- 步骤1: 停止应用写入（应用层操作）
-- 步骤2: 确认主备同步完成
SELECT ARCH_NAME,
       ARCH_STATUS,
       (SELECT CUR_LSN FROM V$RLOG) - ARCH_FLUSH_LSN AS LSN_GAP
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'SYNC');
-- 确认LSN_GAP=0

-- 步骤3: 通过dmmonitor或dmwatcher执行切换
-- 在dmmonitor命令行执行:
-- switchover <group_name>.<instance_name>
-- 或使用dmwatcher命令:
-- dmwatcher switchover

-- 步骤4: 确认切换后角色
SELECT NAME AS INSTANCE_NAME,
       STATUS,
       DATABASE_ROLE
  FROM V$INSTANCE;

-- 步骤5: 应用重连新主库
-- 步骤6: 验证业务正常
```

## 故障Failover步骤

```sql
-- 故障Failover（主库故障，备库提升为主库）
-- 前提条件:
-- 1. 主库无法恢复或确认宕机
-- 2. 守护进程已检测到主库故障
-- 3. 确认无脑裂（仅一个主库）

-- 步骤1: 确认主库故障
SELECT NAME, STATUS, DATABASE_ROLE
  FROM V$INSTANCE;
-- 如主库不可连接，确认宕机

-- 步骤2: 通过dmmonitor执行故障切换
-- 在dmmonitor命令行执行:
-- failover <group_name>.<instance_name>

-- 步骤3: 备库提升为主库后确认角色
SELECT NAME AS INSTANCE_NAME,
       STATUS,
       DATABASE_ROLE
  FROM V$INSTANCE;

-- 步骤4: 应用重连新主库
-- 步骤5: 故障主库恢复后作为备库重新加入
-- 步骤6: 通过dmmonitor重建同步关系
```

## 回滚方案

```sql
-- Switchover回滚（切换后发现问题）
-- 方法: 再次执行switchover切回原主库
-- 前提: 新主库可正常工作，旧主库已作为备库同步
-- dmmonitor命令: switchover <group_name>.<instance_name>

-- Failover回滚（不推荐，可能导致数据不一致）
-- 方法: 将原主库恢复后作为备库重新加入集群
-- 前提: 原主库可恢复
-- 1. 在原主库执行: dmrman restore + recover
-- 2. 以备库模式启动原主库
-- 3. 通过dmmonitor将原主库加入集群
```

## 切换检查清单

1. 确认切换前LSN差距为0（switchover）
2. 确认守护进程状态正常
3. 确认MAL链路正常
4. 确认OGID一致
5. 确认应用已停止写入（switchover）
6. 切换后确认新主库角色为PRIMARY
7. 切换后确认新备库角色为STANDBY
8. 确认应用已重连新主库
9. 确认业务功能正常
10. 保留回滚预案
