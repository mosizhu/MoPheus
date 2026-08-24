---


name: "db-dm-dr-drill-plan"
description: "达梦容灾切换演练方案技能（只读方案）。核心能力：生成容灾演练方案，覆盖故障注入、数据守护切换执行、业务验证与回退的步骤序列及演练SOP。适用场景：容灾演练规划、故障注入设计、切换验证与回退步骤。禁用场景：不实际注入故障、不执行容灾切换、不操作生产流量，仅产出演练方案与步骤。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 容灾切换演练方案

生成达梦数据守护容灾切换演练方案，覆盖故障注入、切换执行、业务验证与回退。

## 核心能力
- 生成机房级/地域级容灾演练方案
- 故障注入设计（主库宕机/网络分区/守护进程故障）
- 数据守护切换执行步骤（Switchover/Failover）
- 业务验证检查清单
- 回退步骤与数据一致性校验
- 演练SOP与时间线规划

## 适用场景
- 容灾演练规划
- 故障注入方案设计
- 切换验证与回退步骤准备
- 灾备合规验证

## 禁用场景
- 不实际注入故障
- 不执行容灾切换
- 不操作生产流量
- 不修改线上架构
- 仅产出演练方案与步骤

## 操作模板

```sql
-- ========== 1. 演练前状态基线 ==========
-- 数据守护状态基线
SELECT NAME, INSTANCE_NAME, STATUS$, MODE$, DATABASE_ROLE
  FROM V$INSTANCE;

SELECT WATCHER_ID, STATUS, DW_TYPE, DW_MODE,
       INST_OGUID, INST_STATUS
  FROM V$DMWATCHER;

SELECT MAL_NAME, SOURCE_SITE, DEST_SITE, LINK_STATUS
  FROM V$DMMAL_INFO;

-- RLOG同步基线
SELECT CUR_LSN, CLSN, PLDN, FLUSH_LSN,
       (CUR_LSN - FLUSH_LSN) AS LSN_GAP
  FROM V$RLOG;

-- ========== 2. 数据一致性基线 ==========
-- 关键表行数基线
SELECT OWNER, TABLE_NAME, NUM_ROWS
  FROM DBA_TABLES
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
   AND NUM_ROWS > 0
   AND ROWNUM <= 50;

-- 备份检查（演练前必须有备份）
SELECT BACKUP_ID, BACKUP_TYPE, STATUS, START_TIME
  FROM V$BACKUPSET
 ORDER BY START_TIME DESC;

-- ========== 3. 故障注入方案 ==========
-- 方案A: 主库宕机模拟
-- 1. 在主库执行: shutdown abort (模拟宕机)
-- 2. 观察守护进程自动切换行为
-- 3. 记录切换时间(RTO)
-- 4. 验证备库提升为主库

-- 方案B: 网络分区模拟
-- 1. 断开主备网络连接
-- 2. 观察脑裂行为与防护机制
-- 3. 恢复网络后检查数据一致性

-- 方案C: 守护进程故障
-- 1. 停止守护进程: dmwatcher stop
-- 2. 观察主备状态变化
-- 3. 恢复守护进程后检查

-- ========== 4. 切换执行步骤 ==========
-- Switchover(计划内切换)步骤:
-- 1. 确认主备同步正常(LSN_GAP=0)
-- 2. 应用停止写入
-- 3. 确认备库日志全部应用
-- 4. 执行切换:
--    ALTER DATABASE SWITCHOVER TO STANDBY;
-- 5. 备库提升为主库:
--    ALTER DATABASE SWITCHOVER TO PRIMARY;
-- 6. 应用重连新主库
-- 7. 原主库作为新备库加入

-- Failover(故障切换)步骤:
-- 1. 确认主库故障且不可恢复
-- 2. 停止守护进程
-- 3. 备库强制提升:
--    ALTER DATABASE STANDBY DATABASE PRIMARY;
-- 4. 修改应用连接
-- 5. 故障主库恢复后重建为备库

-- ========== 5. 业务验证检查 ==========
-- 验证新主库状态
SELECT NAME, DATABASE_ROLE, OPEN_MODE, STATUS$
  FROM V$INSTANCE;

-- 验证数据完整性
SELECT COUNT(*) FROM &critical_table;

-- 验证事务可正常执行
-- SELECT 1 AS TEST FROM DUAL;

-- ========== 6. 回退步骤 ==========
-- 回退到原始主库:
-- 1. 确认原主库恢复
-- 2. 同步数据到原主库
-- 3. 反向Switchover
-- 4. 验证状态恢复

-- ========== 7. 演练后检查 ==========
-- 数据一致性校验
SELECT NAME, DATABASE_ROLE, OPEN_MODE,
       CHECKPOINT_CHANGE#
  FROM V$DATABASE;

-- 归档连续性
SELECT STATUS, COUNT(*) AS CNT
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 1
 GROUP BY STATUS;
```

## 演练方案输出

1. **演练时间线**：各阶段时间安排
2. **故障注入方案**：具体故障场景与操作
3. **切换执行SOP**：步骤序列与命令
4. **业务验证清单**：验证项与检查方法
5. **回退方案**：回退步骤与数据一致性校验
