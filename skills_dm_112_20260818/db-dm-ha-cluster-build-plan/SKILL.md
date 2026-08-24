---


name: "db-dm-ha-cluster-build-plan"
description: "达梦数据守护集群部署方案技能（只读方案）。核心能力：生成主备/Watcher架构部署方案、dmmal.ini/dmwatcher.ini/dmmonitor.ini完整配置、MAL链路规划、同步模式选型（SYNC/ASYNC/TIMELY）、主备初始化步骤。适用场景：数据守护集群搭建规划、主备环境初始化、容灾环境建设、同步模式选型。禁用场景：不实际搭建数据守护、不修改实例配置、不启动守护进程、仅产出方案与步骤。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦数据库主库实例地址（host:port）"
  - name: "cluster_type"
    type: "string"
    required: false
    default: ""
    desc: "集群类型（primary_standby/primary_primary），可选"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 数据守护集群部署方案

生成达梦数据守护（Data Watch）集群完整部署方案，覆盖主备/Watcher架构、dmmal.ini/dmwatcher.ini/dmmonitor.ini配置、MAL链路规划与同步模式选型。

## 核心能力
- 主备/Watcher架构规划（主库/备库/守护进程/监控器）
- dmmal.ini配置方案生成（MAL链路通信配置）
- dmwatcher.ini配置方案生成（守护进程配置）
- dmmonitor.ini配置方案生成（监控器配置）
- 同步模式选型建议（SYNC/ASYNC/TIMELY）
- 主备初始化与主备切换步骤

## 适用场景
- 数据守护集群搭建规划
- 主备环境初始化
- 容灾环境建设
- 同步模式选型
- 主主架构规划

## 禁用场景
- 不实际搭建数据守护
- 不修改实例配置
- 不启动守护进程
- 不创建实际MAL链路
- 仅产出方案与步骤
- 自包含、单一职责

## 推理框架

```text
[用户请求: 数据守护搭建]
    |
    +-- 架构选型?
    |     +-- 主备(1主N备) --> MAL配置 + 守护进程 + 监控器
    |     +-- 主主(双主) --> 双向MAL + 冲突避免策略
    |     +-- 多级级联 --> 主→级联备→备
    |
    +-- 同步模式?
    |     +-- SYNC(同步) --> RPO=0, 适合核心业务, 需低延迟
    |     +-- ASYNC(异步) --> RPO>0, 适合跨机房容灾
    |     +-- TIMELY(即时) --> 近似同步, 适合同城高可用
    |
    +-- 守护模式?
    |     +-- LOCAL(本地) --> 守护进程仅监控不自动切换
    |     +-- GLOBAL(全局) --> 守护进程可自动故障转移
    |
    +-- 部署规划?
    |     +-- 同城双机房 --> 主+备, SYNC/TIMELY, 自动切换
    |     +-- 两地三中心 --> 主+备(同城)+备(异地), 混合同步
    |     +-- 异地容灾 --> 主+备, ASYNC, 手动切换
    |
    +-- 输出: 部署方案 + 配置文件 + 初始化步骤
```

## 步骤1：环境前置检查

```sql
-- ========== 主库实例信息检查 ==========
SELECT NAME AS INSTANCE_NAME,
       INSTANCE_NUMBER,
       STATUS,
       STARTUP_TIME,
       VERSION
  FROM V$INSTANCE;

-- 查询数据库角色与模式
SELECT NAME AS DB_NAME,
       OPEN_MODE,
       DATABASE_ROLE,
       LOG_MODE,
       PROTECTION_MODE
  FROM V$DATABASE;

-- 查询归档状态
SELECT ARCH_MODE,       -- ARCHIVE/NOARCHIVE
       ARCHIVELOG_STATUS,
       ARCHIVELOG_COUNT
  FROM V$ARCHIVELOG;

-- 查询MAL配置是否已存在
SELECT * FROM V$DMMAL_INFO;

-- 检查数据文件总大小（评估备库空间需求）
SELECT TABLESPACE_NAME,
       SUM(BYTES)/1024/1024/1024 AS SIZE_GB,
       COUNT(*) AS FILE_COUNT
  FROM DBA_DATA_FILES
 GROUP BY TABLESPACE_NAME
 ORDER BY SIZE_GB DESC;

-- 检查归档空间
SELECT * FROM V$ARCHIVE_DEST WHERE STATUS = 'VALID';
```

## 步骤2：架构规划

```text
架构方案A：同城双机房（主备自动切换，推荐）
  主库 (机房A): 192.168.1.10:5236  -- GRP1_RT_01 (PRIMARY)
  备库 (机房B): 192.168.2.10:5236  -- GRP1_RT_02 (STANDBY)
  守护进程:   主库+备库各1个
  监控器:     192.168.3.10 (独立服务器)
  同步模式:   SYNC (同步) 或 TIMELY (即时)
  守护模式:   GLOBAL (全局，自动故障转移)
  容灾能力:   RPO=0, RTO<30s

架构方案B：两地三中心（混合同步模式）
  主库 (同城机房A): 192.168.1.10  -- PRIMARY
  备库 (同城机房B): 192.168.2.10  -- STANDBY (SYNC)
  备库 (异地机房C): 192.168.3.10  -- STANDBY (ASYNC)
  同步模式:   同城SYNC + 异地ASYNC
  守护模式:   GLOBAL
  容灾能力:   同城RPO=0, 异地RPO>0

架构方案C：异地容灾（异步模式）
  主库 (主数据中心): 192.168.1.10  -- PRIMARY
  备库 (灾备中心):   192.168.3.10  -- STANDBY
  同步模式:   ASYNC
  守护模式:   LOCAL (手动切换)
  容灾能力:   RPO>0(可接受少量数据丢失), RTO<5min
```

## 步骤3：dmmal.ini配置方案

```ini
-- ============================================================
-- dmmal.ini: MAL链路通信配置（主库和备库均需配置）
-- 文件位置: 达梦安装目录/data/实例名/dmmal.ini
-- ============================================================

-- 方案A: 同城双机房配置
-- 回滚: 删除dmmal.ini文件，重启实例恢复单机模式
[mal_instance0]
  mal_inst_name  = GRP1_RT_01          -- 主库实例名
  mal_host       = 192.168.1.10         -- 主库MAL通信IP
  mal_port       = 5237                 -- 主库MAL通信端口
  mal_inst_host  = 192.168.1.10         -- 主库对外服务IP
  mal_inst_port  = 5236                 -- 主库对外服务端口
  mal_dw_port    = 5238                 -- 主库守护进程通信端口
  mal_inst_dw_port = 5239               -- 主库实例到守护进程端口

[mal_instance1]
  mal_inst_name  = GRP1_RT_02          -- 备库实例名
  mal_host       = 192.168.2.10         -- 备库MAL通信IP
  mal_port       = 5237                 -- 备库MAL通信端口
  mal_inst_host  = 192.168.2.10         -- 备库对外服务IP
  mal_inst_port  = 5236                 -- 备库对外服务端口
  mal_dw_port    = 5238                 -- 备库守护进程通信端口
  mal_inst_dw_port = 5239               -- 备库实例到守护进程端口

[mal_instance2]  -- 两地三中心方案时增加异地备库
  mal_inst_name  = GRP1_RT_03
  mal_host       = 192.168.3.10
  mal_port       = 5237
  mal_inst_host  = 192.168.3.10
  mal_inst_port  = 5236
  mal_dw_port    = 5238
  mal_inst_dw_port = 5239
```

## 步骤4：dmwatcher.ini配置方案

```ini
-- ============================================================
-- dmwatcher.ini: 守护进程配置（主库和备库均需配置）
-- 文件位置: 达梦安装目录/data/实例名/dmwatcher.ini
-- ============================================================

-- 方案A: 同城双机房（全局守护，自动切换）
-- 回滚: 删除dmwatcher.ini，停止守护进程
[GRP1]
  DW_TYPE    = GLOBAL                   -- 守护类型: GLOBAL(全局,自动切换)/LOCAL(本地)
  DW_MODE    = AUTO                     -- 切换模式: AUTO(自动)/MANUAL(手动)
  DW_ERROR_TIME    = 60                 -- 守护进程判定实例故障的超时(秒)
  INST_RECOVER_TIME = 60                -- 主库故障恢复后，备库多久开始同步(秒)
  INST_ERROR_TIME   = 60                -- 实例判定守护进程故障的超时(秒)
  INST_OGUID        = 453332            -- 守护组唯一OGUID
  INST_INI          = /dm/data/GRP1_RT_01/dm.ini  -- 实例dm.ini路径
  INST_AUTO_RESTART = 1                 -- 守护进程自动拉起实例(1=是)
  INST_STARTUP_CMD  = /dm/bin/dmserver  -- 实例启动命令路径
  DW_KEEP_TIME      = 60                -- 守护进程心跳保持时间(秒)

-- DW_TYPE说明:
-- GLOBAL: 全局守护，守护进程可协调自动故障转移
-- LOCAL:  本地守护，仅监控不协调切换

-- DW_MODE说明:
-- AUTO:   主库故障时自动切换备库为主库
-- MANUAL: 主库故障时需手动执行切换命令

-- 方案B: 异地容灾（本地守护，手动切换）
-- [GRP1]
--   DW_TYPE    = LOCAL
--   DW_MODE    = MANUAL
--   ...
```

## 步骤5：dmmonitor.ini配置方案

```ini
-- ============================================================
-- dmmonitor.ini: 监控器配置（仅在监控服务器上配置）
-- 文件位置: 监控服务器/dm/data/dmmonitor.ini
-- ============================================================

-- 回滚: 删除dmmonitor.ini，停止监控器进程
[GRP1]
  MON_DW_IP    = 192.168.1.10:5238     -- 主库守护进程通信地址
  MON_DW_IP    = 192.168.2.10:5238     -- 备库守护进程通信地址
  MON_DW_IP    = 192.168.3.10:5238     -- 异地备库守护进程通信地址(两地三中心)
  MON_CHECK_INTERVAL = 60              -- 监控检查间隔(秒)
  MON_CONN_TIMEOUT   = 60              -- 监控连接超时(秒)
  MON_LOGIN_TIMEOUT  = 60              -- 监控登录超时(秒)

-- 监控器模式:
-- 确认监控器(Confirm Monitor): 具有确认故障转移的权限
--   - 同一守护组只能有一个确认监控器
--   - 主库故障时，确认监控器参与自动切换决策
-- 非确认监控器: 仅监控显示，不参与切换
```

## 步骤6：主备初始化步骤

```bash
# ============================================================
# 数据守护初始化步骤（参考命令）
# ============================================================

# 步骤1: 在主库上做全量备份
# dmrman CTLSTMT="BACKUP DATABASE '/dm/data/GRP1_RT_01/dm.ini' FULL TO BACKUP_FILE_1 BACKUPSET '/dm/backup/full'"
# 或在线备份: SQL> BACKUP DATABASE FULL TO BACKUPSET '/dm/backup/full';

# 步骤2: 在备库上恢复
# dmrman CTLSTMT="RESTORE DATABASE '/dm/data/GRP1_RT_02/dm.ini' FROM BACKUPSET '/dm/backup/full'"
# dmrman CTLSTMT="RECOVER DATABASE '/dm/data/GRP1_RT_02/dm.ini' FROM BACKUPSET '/dm/backup/full'"
# dmrman CTLSTMT="RECOVER DATABASE '/dm/data/GRP1_RT_02/dm.ini' UPDATE DB_MAGIC"

# 步骤3: 配置dm.ini参数（主库和备库均需修改）
# 在主库dm.ini中设置:
#   ALTER DATABASE PRIMARY;
#   -- 设置MAL_INI=1
#   SP_SET_PARA_VALUE(1, 'MAL_INI', 1);
#   -- 设置ARCH_INI=1
#   SP_SET_PARA_VALUE(1, 'ARCH_INI', 1);

# 在备库dm.ini中设置:
#   ALTER DATABASE STANDBY;
#   SP_SET_PARA_VALUE(1, 'MAL_INI', 1);
#   SP_SET_PARA_VALUE(1, 'ARCH_INI', 1);

# 步骤4: 创建dmarch.ini（归档配置）
# 主库dmarch.ini:
# [ARCHIVE_REALTIME]
#   ARCH_TYPE     = REALTIME            -- 同步模式: REALTIME(SYNC)/ASYNC/TIMELY
#   ARCH_DEST     = GRP1_RT_02          -- 备库实例名
#   ARCH_INCOMING_PATH = /dm/data/GRP1_RT_01/arch
# [ARCHIVE_LOCAL]
#   ARCH_TYPE     = LOCAL
#   ARCH_DEST     = /dm/data/GRP1_RT_01/arch
#   ARCH_FILE_SIZE = 128               -- 归档文件大小(MB)
#   ARCH_SPACE_LIMIT = 0               -- 归档空间限制(0=不限制)

# 步骤5: 启动顺序
# 1. 启动主库实例(MOUNT状态): dmserver /dm/data/GRP1_RT_01/dm.ini mount
# 2. 启动备库实例(MOUNT状态): dmserver /dm/data/GRP1_RT_02/dm.ini mount
# 3. 设置主库OGUID: SQL> SP_SET_OGUID(453332);
# 4. 设置备库OGUID: SQL> SP_SET_OGUID(453332);
# 5. 主库切换到PRIMARY: SQL> ALTER DATABASE PRIMARY;
# 6. 备库切换到STANDBY: SQL> ALTER DATABASE STANDBY;
# 7. 启动主库守护进程: dmwatcher /dm/data/GRP1_RT_01/dmwatcher.ini
# 8. 启动备库守护进程: dmwatcher /dm/data/GRP1_RT_02/dmwatcher.ini
# 9. 启动监控器: dmmonitor /dm/data/dmmonitor.ini
```

## 步骤7：部署后验证

```sql
-- ========== 数据守护状态验证 ==========

-- 1. 实例角色验证
SELECT NAME, DATABASE_ROLE, OPEN_MODE, PROTECTION_MODE
  FROM V$DATABASE;
-- 预期: 主库 DATABASE_ROLE=PRIMARY, 备库 DATABASE_ROLE=STANDBY

-- 2. MAL链路状态
SELECT * FROM V$DMMAL_INFO;
-- 预期: 所有实例 MAL_STATUS=CONNECTED

-- 3. 守护进程状态
SELECT * FROM V$DMWATCHER;
-- 预期: DW_STATUS=OPEN, DW_SUB_STATUS=STARTUP

-- 4. 归档同步状态
SELECT ARCH_TYPE, ARCH_DEST, ARCH_STATUS, ARCH_SEQ
  FROM V$ARCHIVELOG
 WHERE ARCH_TYPE = 'REALTIME';
-- 预期: ARCH_STATUS=VALID

-- 5. 同步延迟检查
SELECT *
  FROM V$REPLICATION_STATUS
 WHERE REP_TYPE = 'DATA_GUARD';

-- 监控器命令验证:
-- show          -- 查看守护组全局状态
-- show monitor  -- 查看监控器状态
-- tip           -- 查看告警信息
-- login         -- 登录确认监控器
-- switchover    -- 执行主备切换
-- takeover      -- 故障接管
```

## 回滚方案

```bash
# ============================================================
# 数据守护回滚/拆除步骤
# ============================================================

# 1. 停止监控器
# dmmonitor中执行: quit

# 2. 停止守护进程（主库和备库）
# kill -SIGTERM $(pgrep dmwatcher)

# 3. 停止备库实例
# kill -SIGTERM $(pgrep dmserver)  # 在备库服务器上

# 4. 清除备库配置
# 删除备库的 dmmal.ini, dmwatcher.ini, dmarch.ini
# rm /dm/data/GRP1_RT_02/dmmal.ini
# rm /dm/data/GRP1_RT_02/dmwatcher.ini
# rm /dm/data/GRP1_RT_02/dmarch.ini

# 5. 清除主库配置
# 删除主库的 dmmal.ini, dmwatcher.ini, dmarch.ini
# rm /dm/data/GRP1_RT_01/dmmal.ini
# rm /dm/data/GRP1_RT_01/dmwatcher.ini
# rm /dm/data/GRP1_RT_01/dmarch.ini

# 6. 主库恢复单机模式
# SQL> SP_SET_PARA_VALUE(1, 'MAL_INI', 0);
# SQL> SP_SET_PARA_VALUE(1, 'ARCH_INI', 0);
# 重启主库实例

# 7. 清理监控器配置
# rm /dm/data/dmmonitor.ini
```

## 同步模式选型决策表

| 模式 | RPO | 性能影响 | 网络要求 | 适用场景 |
|------|-----|----------|----------|----------|
| SYNC(同步) | 0 | 高(等备库确认) | 延迟<2ms | 核心业务、金融交易 |
| TIMELY(即时) | ≈0 | 中(快速确认) | 延迟<5ms | 同城高可用 |
| ASYNC(异步) | >0 | 低(不等备库) | 无严格要求 | 异地容灾、报表 |
