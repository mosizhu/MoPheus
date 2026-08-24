---


name: "db-dm-data-guard-setup"
description: "达梦数据守护搭建方案技能。核心能力：生成dmmal.ini、dmwatcher.ini、dmmonitor.ini配置、主备初始化、同步模式选择方案。适用场景：数据守护搭建规划、主备环境初始化、同步模式选型。禁用场景：不实际搭建数据守护、不修改实例配置、不启动守护进程，仅产出方案与步骤。"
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
# 达梦 数据守护搭建方案

生成达梦数据守护搭建方案，包括dmmal.ini、dmwatcher.ini、dmmonitor.ini配置与主备初始化步骤。

## 核心能力
- 生成dmmal.ini配置方案
- 生成dmwatcher.ini配置方案
- 生成dmmonitor.ini配置方案
- 主备初始化步骤
- 同步模式选型建议

## 适用场景
- 数据守护搭建规划
- 主备环境初始化
- 同步模式选型
- 容灾环境建设

## 禁用场景
- 不实际搭建数据守护
- 不修改实例配置
- 不启动守护进程
- 不创建实际MAL链路
- 仅产出方案与步骤
- 自包含、单一职责

## 查询当前实例信息

```sql
-- 查询主库实例信息
SELECT NAME AS INSTANCE_NAME,
       INSTANCE_NUMBER,
       STATUS,
       STARTUP_TIME,
       VERSION
  FROM V$INSTANCE;

-- 查询数据库信息
SELECT NAME AS DB_NAME,
       OPEN_MODE,
       DATABASE_ROLE,
       LOG_MODE
  FROM V$DATABASE;

-- 查询当前同步相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('DW_MODE',
                     'MAL_INI',
                     'ARCH_INI',
                     'OGUID',
                     'PORT_NUM',
                     'MAL_IP',
                     'MAL_PORT',
                     'DW_PORT')
 ORDER BY PARA_NAME;

-- 查询归档模式（搭建前需为ARCHIVELOG）
SELECT NAME AS DB_NAME,
       LOG_MODE
  FROM V$DATABASE;
```

## 同步模式选型

```sql
-- 查询当前DW_MODE配置
SELECT PARA_VALUE AS DW_MODE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'DW_MODE';

-- 同步模式选型建议:
-- SYNC（同步）:
--   - 主库等待备库确认后才提交
--   - RPO=0，数据零丢失
--   - 适用: 金融/关键业务，对数据一致性要求极高
--   - 代价: 主库写入性能受备库影响

-- ASYNC（异步）:
--   - 主库不等待备库确认
--   - RPO>0，可能丢失少量数据
--   - 适用: 对性能要求高，可容忍少量数据丢失
--   - 代价: 故障时可能丢失未同步日志

-- TIMELY（实时）:
--   - 主库实时发送Redo日志到备库
--   - RPO≈0，延迟极小
--   - 适用: 兼顾数据安全与性能
--   - 代价: 网络带宽要求较高

-- 查询网络配置
SELECT PARA_NAME,
       PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('PORT_NUM', 'SVR_IP', 'LISTEN_IP');
```

## 生成dmmal.ini配置方案

```sql
-- dmmal.ini配置方案（主备库均需配置，内容一致）
-- 注意: 以下为方案模板，实际部署需替换IP/端口

-- 配置内容示例:
-- MAL_CHECK_INTERVAL = 5          -- MAL链路检测间隔(秒)
-- MAL_CONN_FAIL_INTERVAL = 5      -- MAL连接失败间隔
-- MAL_CHECK_TIMEOUT = 5           -- MAL检测超时
-- MAL_LOGIN_TIMEOUT = 15          -- MAL登录超时
--
-- [MAL_INST_1]
-- MAL_INST_NAME = DM01            -- 主库实例名
-- MAL_HOST = 192.168.1.10         -- 主库MAL通信IP
-- MAL_PORT = 5261                 -- 主库MAL端口
-- MAL_DW_PORT = 5262              -- 主库守护端口
-- MAL_INST_HOST = 192.168.1.10    -- 主库实例IP
-- MAL_INST_PORT = 5236            -- 主库实例端口
--
-- [MAL_INST_2]
-- MAL_INST_NAME = DM02            -- 备库实例名
-- MAL_HOST = 192.168.1.11         -- 备库MAL通信IP
-- MAL_PORT = 5261                 -- 备库MAL端口
-- MAL_DW_PORT = 5262              -- 备库守护端口
-- MAL_INST_HOST = 192.168.1.11    -- 备库实例IP
-- MAL_INST_PORT = 5236            -- 备库实例端口

-- 查询当前端口配置作为参考
SELECT PARA_NAME,
       PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('PORT_NUM', 'SVR_IP');
```

## 生成dmwatcher.ini与dmmonitor.ini配置方案

```sql
-- dmwatcher.ini配置方案（每个节点配置各自的守护进程）
-- 配置内容示例:
-- [GRP1]
-- DW_TYPE = GLOBAL               -- 守护类型(GLOBAL=全局/LOCAL=本地)
-- DW_MODE = AUTO                  -- 守护模式(AUTO=自动/MANUAL=手动)
-- DW_ERROR_WAIT = 10              -- 故障等待时间(秒)
-- DW_ERROR_TIME = 600             -- 故障超时时间(秒)
-- INST_OGUID = 453332             -- OGUID(主备一致)
-- INST_INI = /dmdata/dm.ini       -- 实例配置文件路径
-- INST_AUTO_RESTART = 1           -- 自动重启
-- INST_STARTUP_CMD = dmserver /dmdata/dm.ini  -- 启动命令
-- INST_LOGIN = SYSDBA             -- 登录用户
-- INST_PWD = SYSDBA              -- 登录密码

-- dmmonitor.ini配置方案（监控端配置）
-- 配置内容示例:
-- MON_DW_CONFIRM = 0             -- 是否确认模式(0=非确认/1=确认)
-- MON_LOG_PATH = /dmdata/log     -- 日志路径
-- [GRP1]
-- MON_INST_OGUID = 453332         -- OGUID
-- MON_INST_IP = 192.168.1.10      -- 主库MAL_IP
-- MON_INST_PORT = 5261            -- 主库MAL_PORT
-- MON_DW_IP = 192.168.1.10        -- 主库DW_IP
-- MON_DW_PORT = 5262              -- 主库DW_PORT
-- MON_INST_IP2 = 192.168.1.11     -- 备库MAL_IP
-- MON_INST_PORT2 = 5261           -- 备库MAL_PORT
-- MON_DW_IP2 = 192.168.1.11       -- 备库DW_IP
-- MON_DW_PORT2 = 5262             -- 备库DW_PORT

-- 查询当前守护进程配置作为参考
SELECT DW_NAME,
       DW_STATUS,
       DW_MODE
  FROM V$DMWATCHER;

SELECT PARA_NAME,
       PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('OGUID', 'DW_MODE', 'DW_ERROR_WAIT');
```

## 主备初始化步骤

```sql
-- 步骤1: 主库开启归档模式（如未开启）
-- ALTER DATABASE MOUNT;
-- ALTER DATABASE ARCHIVELOG;
-- ALTER DATABASE OPEN;

-- 步骤2: 主库设置OGUID
-- SP_SET_PARA_VALUE(1, 'OGUID', 453332);

-- 步骤3: 主库设置为PRIMARY模式
-- SP_SET_PARA_VALUE(1, 'DW_MODE', 'SYNC');
-- ALTER DATABASE PRIMARY;

-- 步骤4: 主库全量备份
-- dmrman backup database '/dmdata/dm.ini' full backupset '/backup/full_20260814';

-- 步骤5: 备库恢复
-- dmrman restore database '/dmdata/dm.ini' from backupset '/backup/full_20260814';
-- dmrman recover database '/dmdata/dm.ini' with archivedir '/dmdata/arch';
-- dmrman recover database '/dmdata/dm.ini' update db_magic;

-- 步骤6: 备库设置为STANDBY模式
-- SP_SET_PARA_VALUE(1, 'OGUID', 453332);
-- SP_SET_PARA_VALUE(1, 'DW_MODE', 'SYNC');
-- ALTER DATABASE STANDBY;

-- 步骤7: 配置MAL归档（主库dm.ini添加）
-- ARCH_INI = 1
-- 主库dmarc.ini:
-- [ARCHIVE_REALTIME]
-- ARCH_TYPE = TIMELY
-- ARCH_DEST = DM02
-- 备库dmarc.ini:
-- [ARCHIVE_REALTIME]
-- ARCH_TYPE = TIMELY
-- ARCH_DEST = DM01

-- 步骤8: 启动守护进程
-- dmwatcher /dmdata/dmwatcher.ini

-- 步骤9: 启动监控器
-- dmmonitor /dmdata/dmmonitor.ini
```

## 回滚方案

```sql
-- 回滚: 关闭数据守护
-- 1. 停止监控器: dmmonitor stop
-- 2. 停止守护进程: dmwatcher stop（主备均执行）
-- 3. 关闭MAL: SP_SET_PARA_VALUE(1, 'MAL_INI', 0)
-- 4. 关闭归档: SP_SET_PARA_VALUE(1, 'ARCH_INI', 0)
-- 5. 重启实例使配置生效
-- 6. 备库恢复为独立实例
```

## 搭建检查清单

1. 确认主库归档模式为ARCHIVELOG
2. 确认dmmal.ini配置主备一致
3. 确认OGID主备一致
4. 确认DW_MODE选择合适的同步模式
5. 确认备库已完成备份恢复
6. 确认MAL链路连通（telnet测试MAL_PORT）
7. 确认守护进程正常启动（DW_STATUS=OPEN）
8. 确认主备同步正常（ARCH_STATUS=ACTIVE）
9. 保留回滚方案
