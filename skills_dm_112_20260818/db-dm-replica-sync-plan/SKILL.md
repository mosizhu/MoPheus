---


name: "db-dm-replica-sync-plan"
description: "达梦主备数据补偿方案技能（只读方案）。核心能力：生成归档日志追赶、备库重建（备份恢复）、重新加入数据守护的步骤序列。适用场景：主备数据不一致修复、备库数据发散、归档间隙填补。禁用场景：不实际执行修复操作、不修改业务数据，仅产出方案与步骤。"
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
# 达梦 主备数据补偿方案

针对达梦数据守护主备不一致场景，生成数据补偿与备库重建方案，仅产出方案不执行修复。

## 核心能力
- 归档间隙检测与日志追赶方案
- 备库重建方案（备份恢复+重建复制）
- 重新加入数据守护步骤
- 回滚预案

## 适用场景
- 主备数据不一致修复
- 备库数据发散
- 归档间隙填补
- 备库重建

## 禁用场景
- 不实际执行修复操作
- 不跳过未知事务
- 不修改业务数据
- 不修改集群配置
- 仅产出方案与步骤

## 识别/检查规则
1. 间隙检测：V$ARCHIVED_LOG检查归档日志连续性
2. LSN差距：V$RLOG对比主备LSN差距
3. 守护状态：V$DMWATCHER确认守护进程状态
4. 备库状态：V$INSTANCE确认备库角色与模式

## 操作模板

```sql
-- ========== 1. 间隙检测 ==========
-- 检查归档日志连续性
SELECT SEQUENCE#, FIRST_CHANGE#, NEXT_CHANGE#, ARCHIVED, STATUS, COMPLETION_TIME
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 7
 ORDER BY SEQUENCE#;

-- 检查归档间隙
SELECT SEQUENCE#, FIRST_CHANGE#, NEXT_CHANGE#,
       LAG(NEXT_CHANGE#) OVER (ORDER BY SEQUENCE#) AS PREV_CHANGE
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 1
 ORDER BY SEQUENCE#;

-- ========== 2. LSN差距分析 ==========
SELECT NAME, CUR_LSN, FLUSH_LSN, CLSN FROM V$RLOG;
-- 备库执行
-- SELECT NAME, APPLY_LSN, CLSN FROM V$RLOG;

-- ========== 3. 守护状态检查 ==========
SELECT NAME, SVR_MODE, DB_MODE, STATUS, CTL_STATUS
  FROM V$DMWATCHER;
SELECT NAME, ROLE$, STATUS$, MODE$ FROM V$INSTANCE;
```

## 方案模板

```
-- 方案A: 归档日志追赶（小间隙）
1. 在主库确认缺失的归档日志序列号
2. 将缺失归档日志复制到备库
3. 在备库注册归档日志
4. 重启备库同步进程
5. 验证LSN一致性

-- 方案B: 备库重建（大间隙/数据发散）
1. 在主库执行全量备份
   BACKUP DATABASE FULL TO "/dm_backup/rebuild_&date" BACKUPSET "/dm_backup/rebuild_&date";
2. 传输备份集到备库
3. 停止备库守护进程
4. 在备库执行恢复
   RESTORE DATABASE FROM "/dm_backup/rebuild_&date" BACKUPSET "/dm_backup/rebuild_&date";
   RECOVER DATABASE FROM "/dm_backup/rebuild_&date" BACKUPSET "/dm_backup/rebuild_&date";
5. 启动备库到MOUNT状态
6. 重启守护进程，自动加入数据守护
7. 验证主备同步状态

-- 回滚方案
- 归档追赶失败: 保持备库当前状态，走方案B重建
- 重建失败: 检查备份集完整性，重新执行恢复
```

## 输出格式
- 间隙分析报告：SEQUENCE#、FIRST_CHANGE#、NEXT_CHANGE#、是否连续
- LSN差距：主库CUR_LSN、备库APPLY_LSN、差距
- 修复方案：方案A/B步骤
- 风险评估：修复风险与回滚预案

## 异常处理
- 归档日志缺失 -> 检查是否被清理，可能需要走重建方案
- LSN差距无法追赶 -> 直接走备库重建方案
- 守护进程异常 -> 先检查dmmal.ini配置，再重启守护
