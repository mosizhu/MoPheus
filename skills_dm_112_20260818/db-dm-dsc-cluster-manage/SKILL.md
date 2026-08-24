---


name: "db-dm-dsc-cluster-manage"
description: "达梦DSC集群管理技能。核心能力：查询V$DSC_EP_INFO、V$ASM_DISK、V$ASM_DISKGROUP，获取DSC节点状态、共享存储(ASM)状态、集群投票盘、DSC配置。适用场景：DSC集群巡检、ASM存储状态检查、节点状态确认、DSC配置验证。禁用场景：不执行节点启停、不修改ASM配置、不执行投票盘操作。"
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
# 达梦 DSC集群管理

查询达梦DSC（DM Shared Cluster）集群状态，包括DSC节点状态、共享存储（ASM）状态、投票盘与DSC配置。

## 核心能力
- 查询V$DSC_EP_INFO DSC节点状态
- 描询V$ASM_DISK ASM磁盘状态
- 查询V$ASM_DISKGROUP ASM磁盘组状态
- 查询集群投票盘（Voting Disk）
- 检查DSC配置

## 适用场景
- DSC集群巡检
- ASM存储状态检查
- 节点状态确认
- DSC配置验证
- 集群健康度评估

## 禁用场景
- 不执行节点启停
- 不修改ASM配置
- 不执行投票盘操作
- 不修改DSC配置
- 自包含、单一职责

## 查询DSC节点状态

```sql
-- 查询DSC节点信息
SELECT EP_NAME,
       EP_SEQNO,
       EP_INST_NAME,
       EP_HOST,
       EP_PORT,
       EP_DW_PORT,
       EP_ASMSN_PORT,
       EP_STATUS,
       EP_MODE
  FROM V$DSC_EP_INFO
 ORDER BY EP_SEQNO;

-- DSC节点字段说明:
-- EP_NAME:      节点名
-- EP_SEQNO:     节点序号
-- EP_INST_NAME: 实例名
-- EP_HOST:      节点IP
-- EP_PORT:      实例端口
-- EP_STATUS:    节点状态(OK/ERROR)
-- EP_MODE:      节点模式

-- 查询DSC相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('DSC_N_CRSO',
                     'DSC_N_SLAB',
                     'DSC_N_TRX',
                     'DSC_N_SESS',
                     'DSC_TRACE',
                     'DSC_ENABLE',
                     'ASM_INI',
                     'DSC_INI')
 ORDER BY PARA_NAME;
```

## 查询ASM磁盘与磁盘组

```sql
-- 查询ASM磁盘信息
SELECT DISK_NAME,
       GROUP_ID,
       DISK_ID,
       TOTAL_MB,
       FREE_MB,
       OS_MB,
       PATH,
       HEADER_STATUS,
       MODE_STATUS,
       STATE,
       MOUNT_STATUS
  FROM V$ASM_DISK
 ORDER BY GROUP_ID, DISK_ID;

-- 查询ASM磁盘组
SELECT GROUP_NAME,
       GROUP_ID,
       STATE,
       TYPE,
       TOTAL_MB,
       FREE_MB,
       USABLE_FILE_MB,
       OFFLINE_DISKS,
       COMPATIBILITY
  FROM V$ASM_DISKGROUP
 ORDER BY GROUP_ID;

-- ASM磁盘组字段说明:
-- STATE:        磁盘组状态(CONNECTED/MOUNTED/DISMOUNTED)
-- TYPE:         磁盘组类型(EXTERN/NORMAL/HIGH)
-- TOTAL_MB:     总容量(MB)
-- FREE_MB:      空闲容量(MB)
-- USABLE_FILE_MB: 可用文件空间
```

## 查询ASM磁盘组使用详情

```sql
-- 查询ASM文件
SELECT FILE_NUMBER,
       GROUP_ID,
       FILE_TYPE,
       BYTES/1024/1024 AS SIZE_MB,
       CREATION_DATE
  FROM V$ASM_FILE
 ORDER BY GROUP_ID, FILE_NUMBER;

-- 查询ASM别名
SELECT GROUP_ID,
       FILE_NUMBER,
       ALIAS_NAME,
       BASE_NAME
  FROM V$ASM_ALIAS
 ORDER BY GROUP_ID, FILE_NUMBER;

-- 查询ASM磁盘空间使用率
SELECT GROUP_NAME,
       TOTAL_MB,
       FREE_MB,
       ROUND((TOTAL_MB - FREE_MB) / TOTAL_MB * 100, 2) AS USED_PCT
  FROM V$ASM_DISKGROUP
 ORDER BY GROUP_ID;
```

## 查询DSC实例状态

```sql
-- 查询实例基本信息
SELECT NAME AS INSTANCE_NAME,
       INSTANCE_NUMBER,
       STATUS,
       STARTUP_TIME,
       VERSION
  FROM V$INSTANCE;

-- 查询数据库信息
SELECT NAME AS DB_NAME,
       OPEN_MODE,
       DATABASE_ROLE
  FROM V$DATABASE;

-- 查询DSC集群实例数
SELECT COUNT(*) AS DSC_NODE_COUNT
  FROM V$DSC_EP_INFO;

-- 查询活跃节点数
SELECT COUNT(*) AS ACTIVE_NODES
  FROM V$DSC_EP_INFO
 WHERE EP_STATUS = 'OK';
```

## 查询投票盘与CSS配置

```sql
-- 查询DSC配置参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('DSC_N_CRSO',
                     'DSC_N_SLAB',
                     'DSC_N_TRX',
                     'DSC_N_SESS',
                     'DCR_INI',
                     'CSS_INI',
                     'ASM_INI')
 ORDER BY PARA_NAME;

-- DSC集群配置文件说明:
-- DCR_INI:  DSC集群配置文件(dcrdisk)
-- CSS_INI:  CSS(同步服务)配置文件
-- ASM_INI:  ASM(自动存储管理)配置文件
-- VOTE盘:   投票盘(dcrdisk中配置)

-- 查询ASM实例信息
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME LIKE 'ASM%' OR PARA_NAME LIKE 'DCR%'
 ORDER BY PARA_NAME;
```

## 查询共享存储与锁状态

```sql
-- 查询ASM磁盘IO统计
SELECT DISK_NAME,
       READS,
       WRITES,
       BYTES_READ/1024/1024 AS READ_MB,
       BYTES_WRITTEN/1024/1024 AS WRITE_MB
  FROM V$ASM_DISK_IOSTAT
 ORDER BY DISK_NAME;

-- 查询DSC全局锁信息
SELECT *
  FROM V$DSC_GBS
 WHERE ROWNUM <= 20;

-- 查询DSC锁管理信息
SELECT *
  FROM V$DSC_LOCK
 WHERE ROWNUM <= 20;
```

## DSC集群巡检检查清单

1. 确认所有DSC节点EP_STATUS=OK
2. 确认ASM磁盘组STATE=MOUNTED
3. 确认ASM磁盘空间充足（USED_PCT<80%）
4. 确认所有磁盘HEADER_STATUS=MEMBER
5. 确认投票盘配置正确
6. 确认CSS服务正常运行
7. 确认实例状态为OPEN
8. 确认无离线磁盘（OFFLINE_DISKS=0）
9. 确认节点间网络通信正常
