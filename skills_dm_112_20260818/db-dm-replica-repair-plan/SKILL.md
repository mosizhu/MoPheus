---


name: "db-dm-replica-repair-plan"
description: "达梦复制中断修复方案技能。核心能力：处理归档间隙、备库数据发散，生成日志追赶、备库重建（备份恢复）、重新加入数据守护、MAL链路修复方案。适用场景：备库同步中断修复、归档间隙填补、备库重建、MAL链路修复。禁用场景：不实际执行修复操作、不跳过未知事务、不修改业务数据。"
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
# 达梦 复制中断修复方案

生成达梦数据守护备库复制中断修复方案，覆盖归档间隙、备库数据发散、MAL链路修复场景。

## 核心能力
- 识别归档间隙（archive gap）
- 生成日志追赶方案
- 生成备库重建方案（备份恢复）
- 重新加入数据守护方案
- MAL链路修复方案

## 适用场景
- 备库同步中断修复
- 归档间隙填补
- 备库重建
- MAL链路修复
- 备库数据发散修复

## 禁用场景
- 不实际执行修复操作
- 不跳过未知事务
- 不重建实例
- 不修改业务数据
- 仅产出修复方案与步骤
- 自包含、单一职责

## 诊断复制中断

```sql
-- 检查归档状态
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');

-- 检查LSN差距
SELECT ARCH_DEST AS STANDBY_NAME,
       ARCH_STATUS,
       ARCH_FLUSH_LSN AS STANDBY_LSN,
       (SELECT CUR_LSN FROM V$RLOG) AS PRIMARY_LSN,
       (SELECT CUR_LSN FROM V$RLOG) - ARCH_FLUSH_LSN AS LSN_GAP
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');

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
```

## 归档间隙修复方案

```sql
-- 场景1: 归档间隙（备库缺少部分归档日志）
-- 前提: ARCH_STATUS=STOPPED或INVALID，但MAL链路正常

-- 步骤1: 确认主库归档日志可用
SELECT ARCH_NAME,
       ARCH_STATUS,
       ARCH_FLUSH_LSN AS APPLIED_LSN,
       (SELECT CUR_LSN FROM V$RLOG) AS PRIMARY_LSN
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'SYNC');

-- 步骤2: 确认主库归档日志文件存在
-- 在OS层检查归档目录:
-- ls -la <ARCH_DEST路径>

-- 步骤3: 通过dmmonitor恢复同步
-- 在dmmonitor执行:
-- recover <group_name>.<instance_name>
-- 或重启备库守护进程让其自动追赶:
-- dmwatcher stop && dmwatcher start

-- 步骤4: 确认归档状态恢复
SELECT ARCH_NAME, ARCH_STATUS, ARCH_FLUSH_LSN
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'SYNC');
```

## 备库重建方案

```sql
-- 场景2: 备库数据发散（归档间隙无法追赶，需重建备库）
-- 前提: LSN_GAP过大，归档日志已被清理

-- 步骤1: 主库执行全量备份
-- 在主库执行:
-- dmrman backup database '/dmdata/dm.ini' full backupset '/backup/full_20260814';

-- 步骤2: 传输备份集到备库
-- scp -r /backup/full_20260814 standby:/backup/

-- 步骤3: 停止备库
-- 在备库执行: dmserver stop

-- 步骤4: 备库恢复
-- 在备库执行:
-- dmrman restore database '/dmdata/dm.ini' from backupset '/backup/full_20260814';
-- dmrman recover database '/dmdata/dm.ini' with archivedir '/dmdata/arch';
-- dmrman recover database '/dmdata/dm.ini' update db_magic;

-- 步骤5: 以备库模式启动
-- 修改备库dm.ini: DW_MODE保持不变
-- 以mount方式启动: dmserver /dmdata/dm.ini mount

-- 步骤6: 通过dmmonitor将备库重新加入集群
-- 在dmmonitor执行:
-- recover <group_name>.<instance_name>

-- 步骤7: 确认同步恢复
SELECT ARCH_NAME,
       ARCH_STATUS,
       ARCH_FLUSH_LSN,
       (SELECT CUR_LSN FROM V$RLOG) - ARCH_FLUSH_LSN AS LSN_GAP
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'SYNC');
```

## MAL链路修复方案

```sql
-- 场景3: MAL链路中断
-- 前提: V$DMMAL_INFO无记录或连接异常

-- 步骤1: 检查MAL配置
SELECT MAL_NAME,
       MAL_INST_NAME,
       MAL_HOST,
       MAL_PORT,
       MAL_DW_PORT
  FROM V$DMMAL_INFO;

-- 检查MAL相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MAL_INI',
                     'MAL_CONN_INTERVAL',
                     'MAL_CHECK_INTERVAL')
 ORDER BY PARA_NAME;

-- 步骤2: 检查网络连通性（OS层）
-- ping <MAL_HOST>
-- telnet <MAL_HOST> <MAL_PORT>

-- 步骤3: 检查dmmal.ini配置文件
-- cat /dmdata/dmmal.ini
-- 确认MAL_HOST和MAL_PORT配置正确

-- 步骤4: 重启守护进程恢复MAL链路
-- dmwatcher stop && dmwatcher start

-- 步骤5: 确认MAL链路恢复
SELECT MAL_NAME,
       MAL_INST_NAME,
       MAL_HOST,
       MAL_PORT
  FROM V$DMMAL_INFO;
```

## 修复后验证

```sql
-- 验证主备同步已恢复
SELECT ARCH_NAME,
       ARCH_STATUS,
       ARCH_FLUSH_LSN,
       (SELECT CUR_LSN FROM V$RLOG) - ARCH_FLUSH_LSN AS LSN_GAP
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('TIMELY', 'ASYNC', 'SYNC');

-- 验证守护进程状态
SELECT DW_NAME,
       DW_STATUS,
       DW_MODE
  FROM V$DMWATCHER;

-- 验证实例角色
SELECT NAME,
       STATUS,
       DATABASE_ROLE
  FROM V$INSTANCE;
```

## 修复检查清单

1. 确认归档状态恢复为ACTIVE
2. 确认LSN_GAP持续缩小至0
3. 确认MAL链路正常
4. 确认守护进程状态为OPEN
5. 确认备库角色为STANDBY
6. 确认主备数据一致（关键表行数比对）
7. 保留回滚预案（重建前的备份）
