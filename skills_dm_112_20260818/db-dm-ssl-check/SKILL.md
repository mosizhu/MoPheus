---


name: "db-dm-ssl-check"
description: "达梦SSL/TLS传输加密配置检查技能。核心能力：检查SSL配置（ENABLE_SSL、SSL_CERT_PATH）、证书状态、连接加密状态、客户端SSL强制。适用场景：传输加密合规检查、强制SSL连接、等保/GDPR传输加密项预检。禁用场景：不替换/重新生成证书文件、不修改SSL配置。"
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
# 达梦 SSL/TLS 传输加密配置检查

检查达梦数据库SSL/TLS传输加密配置、证书状态与客户端SSL强制策略。

## 核心能力
- 检查SSL配置参数（ENABLE_SSL、SSL_CERT_PATH等）
- 检查证书状态与路径
- 检查连接加密状态
- 检查客户端SSL强制策略

## 适用场景
- 传输加密合规检查
- 强制SSL连接
- 等保/GDPR传输加密项预检
- 证书状态巡检

## 禁用场景
- 不替换/重新生成证书文件
- 不修改SSL配置参数
- 不修改客户端连接配置
- 证书文件操作属OS级高危，仅检查与建议
- 自包含、单一职责

## 查询SSL配置参数

```sql
-- 查询SSL相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ENABLE_SSL',
                     'SSL_CERT_PATH',
                     'SSL_KEY_PATH',
                     'SSL_CA_PATH',
                     'SVR_ENCRYPT_NAME',
                     'ENABLE_ENCRYPT',
                     'SVR_ENCRYPT_CERT_PATH',
                     'SVR_ENCRYPT_KEY_PATH')
 ORDER BY PARA_NAME;

-- 参数说明:
-- ENABLE_SSL:       是否启用SSL (0=关闭, 1=启用)
-- SSL_CERT_PATH:    证书文件路径
-- SSL_KEY_PATH:     私钥文件路径
-- SSL_CA_PATH:      CA证书路径
-- SVR_ENCRYPT_NAME: 加密算法名称
-- ENABLE_ENCRYPT:   是否启用通信加密
```

## 检查通信加密配置

```sql
-- 查询通信加密相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ENABLE_ENCRYPT',
                     'SVR_ENCRYPT_NAME',
                     'SVR_ENCRYPT_CERT_PATH',
                     'SVR_ENCRYPT_KEY_PATH',
                     'SVR_ENCRYPT_CA_PATH')
 ORDER BY PARA_NAME;

-- 查询加密算法配置
-- SVR_ENCRYPT_NAME 常见值:
-- 空/NULL: 未启用加密
-- SSL_v3:  SSL 3.0
-- TLS_v1:  TLS 1.0
-- TLS_v1_1: TLS 1.1
-- TLS_v1_2: TLS 1.2 (推荐)
```

## 检查连接加密状态

```sql
-- 查询当前会话连接是否加密
SELECT SID,
       CLNT_IP,
       CLNT_USER,
       STATE,
       CREATE_TIME
  FROM V$SESSIONS
 WHERE STATE = 'ACTIVE'
 ORDER BY SID;

-- 查询实例加密通信状态
SELECT NAME AS INSTANCE_NAME,
       STATUS
  FROM V$INSTANCE;

-- 查询数据库角色与模式
SELECT NAME,
       OPEN_MODE,
       DATABASE_ROLE
  FROM V$DATABASE;
```

## 检查证书有效性

```sql
-- 查询证书路径配置
SELECT PARA_NAME,
       PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME LIKE 'SSL%' OR PARA_NAME LIKE 'SVR_ENCRYPT%'
 ORDER BY PARA_NAME;

-- 检查证书文件是否存在（需在OS层执行）
-- 建议在数据库服务器执行以下命令检查:
-- ls -la <SSL_CERT_PATH值>
-- ls -la <SSL_KEY_PATH值>
-- ls -la <SSL_CA_PATH值>
-- openssl x509 -in <证书路径> -text -noout | grep -E "Not Before|Not After|Subject:|Issuer:"
```

## 检查SSL启用状态汇总

```sql
-- SSL启用状态汇总
SELECT CASE
          WHEN (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'ENABLE_SSL') = '1'
          THEN 'SSL_ENABLED'
          ELSE 'SSL_DISABLED'
       END AS SSL_STATUS,
       (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'SVR_ENCRYPT_NAME') AS ENCRYPT_ALGORITHM,
       CASE
          WHEN (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'ENABLE_ENCRYPT') = '1'
          THEN 'ENCRYPT_ENABLED'
          ELSE 'ENCRYPT_DISABLED'
       END AS COMM_ENCRYPT_STATUS;

-- 查询所有安全相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ENABLE_SSL',
                     'ENABLE_ENCRYPT',
                     'SVR_ENCRYPT_NAME',
                     'PWD_POLICY',
                     'ENABLE_AUDIT',
                     'SECURITY_MODE')
 ORDER BY PARA_NAME;
```

## 检查用户SSL约束

```sql
-- 查询用户Profile中是否有SSL相关约束
SELECT USERNAME,
       PROFILE,
       ACCOUNT_STATUS
  FROM DBA_USERS
 ORDER BY USERNAME;

-- 达梦用户SSL约束检查
-- 注意: 达梦通过dm.ini和客户端配置控制SSL, 不通过ALTER USER REQUIRE设置
-- 客户端需在dm_svc.conf中配置:
-- SSL_CERT_PATH=<证书路径>
-- SSL_KEY_PATH=<私钥路径>
-- ENABLE_SSL=1

-- 查询连接来源以评估非加密连接风险
SELECT CLNT_IP,
       COUNT(*) AS CONN_COUNT
  FROM V$SESSIONS
 WHERE CLNT_IP IS NOT NULL
 GROUP BY CLNT_IP
 ORDER BY CONN_COUNT DESC;
```

## SSL安全检查清单

1. 确认ENABLE_SSL=1（SSL已启用）
2. 确认SVR_ENCRYPT_NAME使用TLS_v1_2或更高
3. 确认证书文件存在且未过期
4. 确认私钥文件权限为600
5. 确认客户端dm_svc.conf已配置SSL
6. 确认无明文连接（非加密会话）
7. 确保证书链完整（CA证书配置正确）
