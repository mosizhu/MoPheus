---


name: "db-dm-port-check"
description: "达梦端口开放与连接来源校验技能。核心能力：查询V$INSTANCE、dm.ini配置（PORT_NUM）、监听端口、连接来源IP分布（V$SESSIONS）、远程访问配置。适用场景：端口安全检查、连接来源审计、防火墙策略验证、异常IP检测。禁用场景：不修改防火墙规则、不关闭端口、不阻断连接。"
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
# 达梦 端口开放与连接来源校验

检查达梦数据库监听端口、连接来源IP分布与远程访问配置，检测异常连接来源。

## 核心能力
- 查询V$INSTANCE实例端口配置
- 查询dm.ini配置中的PORT_NUM参数
- 检查监听端口开放状态
- 查询连接来源IP分布（V$SESSIONS）
- 检查远程访问配置

## 适用场景
- 端口安全检查
- 连接来源审计
- 防火墙策略验证
- 异常IP检测

## 禁用场景
- 不修改防火墙规则
- 不关闭端口
- 不修改达梦端口配置
- 不阻断连接
- 自包含、单一职责

## 查询实例端口配置

```sql
-- 查询实例基本信息与端口
SELECT NAME AS INSTANCE_NAME,
       INSTANCE_NUMBER,
       STATUS,
       STARTUP_TIME,
       VERSION
  FROM V$INSTANCE;

-- 查询dm.ini中的端口配置参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('PORT_NUM',
                     'SVR_ENCRYPT_NAME',
                     'ENABLE_ENCRYPT',
                     'LISTEN_IP',
                     'SVR_IP',
                     'EXTERNAL_IP',
                     'USE_RG',
                     'RPC_CONNECT_POOL',
                     'DW_PORT',
                     'DSC_N_CRSO',
                     'MAL_IP')
 ORDER BY PARA_NAME;

-- 查询实例监听信息
SELECT NAME,
       HOST_NAME,
       INSTANCE_NAME,
       VERSION,
       STATUS
  FROM V$INSTANCE;
```

## 查询连接来源IP分布

```sql
-- 查询当前所有会话连接来源
SELECT CLNT_IP AS CLIENT_IP,
       COUNT(*) AS SESSION_COUNT
  FROM V$SESSIONS
 WHERE CLNT_IP IS NOT NULL
 GROUP BY CLNT_IP
 ORDER BY SESSION_COUNT DESC;

-- 查询会话详情（含来源IP、客户端信息）
SELECT SID,
       SERIALIZABLE,
       CLNT_IP AS CLIENT_IP,
       CLNT_HOST AS CLIENT_HOST,
       CLNT_USER AS CLIENT_USER,
       STATE,
       CREATE_TIME,
       CURR_SCHEMA
  FROM V$SESSIONS
 WHERE STATE = 'ACTIVE'
 ORDER BY CLNT_IP, SID;

-- 查询异常来源连接（非白名单IP）
SELECT SID,
       CLNT_IP,
       CLNT_HOST,
       CLNT_USER,
       STATE,
       CREATE_TIME
  FROM V$SESSIONS
 WHERE CLNT_IP IS NOT NULL
   AND CLNT_IP NOT LIKE '127.0.0.1'
   AND CLNT_IP NOT LIKE '10.%'
   AND CLNT_IP NOT LIKE '192.168.%'
   AND CLNT_IP NOT LIKE '172.16.%'
 ORDER BY CLNT_IP;
```

## 查询活跃连接与会话统计

```sql
-- 查询会话状态分布
SELECT STATE,
       COUNT(*) AS CNT
  FROM V$SESSIONS
 GROUP BY STATE
 ORDER BY CNT DESC;

-- 查询各用户的连接数
SELECT CLNT_USER AS USERNAME,
       COUNT(*) AS SESSION_COUNT
  FROM V$SESSIONS
 WHERE CLNT_USER IS NOT NULL
 GROUP BY CLNT_USER
 ORDER BY SESSION_COUNT DESC;

-- 查询长连接会话（连接时间超过1小时）
SELECT SID,
       CLNT_IP,
       CLNT_USER,
       STATE,
       CREATE_TIME,
       SYSDATE - CREATE_TIME AS DURATION
  FROM V$SESSIONS
 WHERE STATE = 'IDLE'
   AND CREATE_TIME < SYSDATE - 1/24
 ORDER BY CREATE_TIME;
```

## 检查远程访问配置

```sql
-- 查询监听IP绑定配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('LISTEN_IP',
                     'SVR_IP',
                     'PORT_NUM');

-- 检查是否存在非本地绑定
-- LISTEN_IP为空表示监听所有网卡(0.0.0.0)
-- LISTEN_IP为127.0.0.1表示仅本地访问
SELECT PARA_NAME,
       PARA_VALUE,
       CASE WHEN PARA_VALUE IS NULL OR PARA_VALUE = '' THEN 'ALL_INTERFACES(0.0.0.0)'
            WHEN PARA_VALUE = '127.0.0.1' THEN 'LOCALHOST_ONLY'
            ELSE 'CUSTOM_IP'
       END AS BIND_DESC
  FROM V$PARAMETER
 WHERE PARA_NAME = 'LISTEN_IP';
```

## 检查数据守护/MAL通信端口

```sql
-- 查询MAL通信端口配置
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MAL_IP',
                     'MAL_PORT',
                     'DW_PORT',
                     'MAL_CONN_INTERVAL')
 ORDER BY PARA_NAME;

-- 查询MAL链路信息
SELECT SOURCE_IP,
       SOURCE_PORT,
       DEST_IP,
       DEST_PORT,
       STATE
  FROM V$DMMAL_INFO;
```

## 端口安全检查清单

1. 确认PORT_NUM为预期端口（默认5236）
2. 确认LISTEN_IP未暴露到公网（非0.0.0.0）
3. 确认无异常来源IP连接
4. 确认无未授权用户的高连接数
5. 确认MAL/DW通信端口仅内部可达
6. 确认防火墙规则限制访问范围
