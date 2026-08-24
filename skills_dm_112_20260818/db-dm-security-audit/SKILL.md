---


name: "db-dm-security-audit"
description: "达梦安全基线综合审计技能（只读）。核心能力：认证安全、网络安全、配置安全、数据安全、审计安全5维度综合审计，等保2.0对照检查，输出安全基线清单与差距分析。适用场景：安全合规审计、等保2.0测评预检、安全基线评估。禁用场景：不修改任何配置、不修改密码策略、不锁定账号，仅只读审计与报告。"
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
# 达梦 安全基线综合审计

从认证、网络、配置、数据、审计5个维度进行安全基线综合审计，对照等保2.0输出差距分析。

## 核心能力
- 认证安全：密码策略、弱密码检测、空密码、过期账号
- 网络安全：SSL/TLS配置、端口绑定、连接来源
- 配置安全：危险参数、权限过大账号、审计开关
- 数据安全：TDE加密、敏感数据识别、脱敏状态
- 审计安全：审计配置、审计日志完整性、合规留存
- 等保2.0对照检查与差距分析

## 适用场景
- 安全合规审计
- 等保2.0三级测评预检
- 安全基线评估
- 监管审计准备

## 禁用场景
- 不修改任何安全配置
- 不修改密码与密码策略
- 不锁定/解锁账号
- 仅只读审计与报告产出

## 审计维度与阈值

| 维度 | 检查项 | 合规标准 | 风险等级 |
|------|--------|----------|----------|
| 认证 | 密码长度 | >=8位 | 高危 |
| 认证 | 密码复杂度 | 大小写+数字+特殊字符 | 高危 |
| 认证 | 密码有效期 | <=90天 | 中危 |
| 认证 | 失败锁定 | >=5次锁定 | 中危 |
| 网络 | SSL传输 | 启用TLS | 高危 |
| 网络 | 端口绑定 | 非0.0.0.0 | 中危 |
| 配置 | 审计开关 | 开启 | 高危 |
| 数据 | 传输加密 | TLS 1.2+ | 高危 |
| 审计 | 日志留存 | >=180天 | 中危 |

## 操作模板

```sql
-- ========== 1. 认证安全审计 ==========
-- 密码策略检查
SELECT SF_GET_PARA_VALUE(1,'PWD_POLICY') AS PWD_POLICY,
       SF_GET_PARA_VALUE(1,'PWD_MIN_LEN') AS PWD_MIN_LEN,
       SF_GET_PARA_VALUE(1,'FAILED_LOGIN_ATTEMPTS') AS FAILED_LOGIN_ATTEMPTS,
       SF_GET_PARA_VALUE(1,'PASSWORD_LOCK_TIME') AS PWD_LOCK_TIME,
       SF_GET_PARA_VALUE(1,'PASSWORD_LIFE_TIME') AS PWD_LIFE_TIME;

-- 用户账号状态检查
SELECT USERNAME, ACCOUNT_STATUS, LOCK_DATE, EXPIRY_DATE,
       DEFAULT_TABLESPACE, PROFILE
  FROM DBA_USERS
 WHERE ACCOUNT_STATUS NOT LIKE '%OPEN%';

-- SYSDBA权限账号检查
SELECT GRANTEE, PRIVILEGE
  FROM DBA_SYS_PRIVS
 WHERE PRIVILEGE IN ('SYSDBA','SYSOPER');

-- ========== 2. 网络安全审计 ==========
-- SSL/TLS配置检查
SELECT SF_GET_PARA_VALUE(1,'ENABLE_SSL') AS ENABLE_SSL,
       SF_GET_PARA_VALUE(1,'SSL_CERT_PATH') AS SSL_CERT_PATH,
       SF_GET_PARA_VALUE(1,'SSL_KEY_PATH') AS SSL_KEY_PATH;

-- 监听端口与绑定地址
SELECT SF_GET_PARA_VALUE(1,'PORT_NUM') AS PORT_NUM,
       SF_GET_PARA_VALUE(1,'LISTEN_IP') AS LISTEN_IP;

-- 连接来源IP分布
SELECT CLNT_IP, COUNT(*) AS CONN_COUNT
  FROM V$SESSIONS
 WHERE CLNT_IP IS NOT NULL
 GROUP BY CLNT_IP
 ORDER BY CONN_COUNT DESC;

-- ========== 3. 配置安全审计 ==========
-- 危险参数检查
SELECT SF_GET_PARA_VALUE(1,'REMOTE_LOGIN_PASSWORDFILE') AS REMOTE_LOGIN,
       SF_GET_PARA_VALUE(1,'ENABLE_AUDIT') AS ENABLE_AUDIT;

-- 权限过大账号检查
SELECT GRANTEE, COUNT(*) AS PRIV_COUNT
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE NOT IN ('SYS','SYSTEM','SYSDBA')
 GROUP BY GRANTEE
 HAVING COUNT(*) > 10
 ORDER BY PRIV_COUNT DESC;

-- PUBLIC角色权限检查
SELECT GRANTEE, PRIVILEGE
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE = 'PUBLIC';

-- ========== 4. 数据安全审计 ==========
-- 加密配置检查
SELECT SF_GET_PARA_VALUE(1,'ENCRYPT_NAME') AS ENCRYPT_NAME;

-- 敏感数据列识别
SELECT OWNER, TABLE_NAME, COLUMN_NAME, DATA_TYPE
  FROM DBA_TAB_COLUMNS
 WHERE DATA_TYPE IN ('VARCHAR','CHAR','CLOB')
   AND (COLUMN_NAME LIKE '%PASSWORD%'
    OR COLUMN_NAME LIKE '%PHONE%'
    OR COLUMN_NAME LIKE '%ID_CARD%'
    OR COLUMN_NAME LIKE '%EMAIL%');

-- ========== 5. 审计安全 ==========
-- 审计配置检查
SELECT SF_GET_PARA_VALUE(1,'AUDIT_FILE_PATH') AS AUDIT_PATH,
       SF_GET_PARA_VALUE(1,'AUDIT_FILE_LIMIT') AS AUDIT_FILE_LIMIT,
       SF_GET_PARA_VALUE(1,'AUDIT_SPACE_LIMIT') AS AUDIT_SPACE_LIMIT;

-- 审计记录查询
SELECT COUNT(*) AS AUDIT_RECORDS,
       MIN(TIMESTAMP#) AS EARLIEST,
       MAX(TIMESTAMP#) AS LATEST
  FROM V$AUDITRECORDS;

-- ========== 6. 等保2.0对照 ==========
-- 身份鉴别: 密码策略、失败锁定
-- 访问控制: 最小权限、权限审计
-- 安全审计: 审计开启、日志留存
-- 入侵防范: SSL加密、端口限制
-- 恶意代码防范: 存储过程权限检查
```

## 审计报告输出

输出结构化安全审计报告，包含：
1. **安全基线清单**：5维度检查结果
2. **差距分析表**：当前状态 vs 合规标准
3. **风险清单**：按严重程度分级
4. **整改建议**：针对每个风险项给出整改方案
