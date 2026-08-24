---


name: "db-dm-password-check"
description: "达梦密码策略与弱密码检测技能。核心能力：查询DBA_PROFILES密码策略（密码有效期、失败登录次数、密码验证函数）、密码复杂度检查、空密码检测、弱认证检测、过期账户检查。适用场景：密码安全审计、弱密码筛查、合规检查、密码策略评估。禁用场景：不修改密码、不修改密码策略、不锁定账号。"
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
# 达梦 密码策略与弱密码检测

查询达梦数据库密码策略配置，检测弱密码与空密码账户，检查密码过期状态，输出密码安全风险评估。

## 核心能力
- 查询DBA_PROFILES密码策略（密码有效期、失败登录次数、密码验证函数）
- 密码复杂度检查
- 空密码检测
- 弱认证检测
- 过期账户检查

## 适用场景
- 密码安全审计
- 弱密码筛查
- 合规检查
- 密码策略评估

## 禁用场景
- 不修改密码
- 不修改密码策略
- 不锁定或解锁账号
- 不创建/删除用户
- 自包含、单一职责

## 查询密码策略配置

```sql
-- 查询所有Profile的密码策略
SELECT PROFILE,
       RESOURCE_NAME,
       LIMIT
  FROM DBA_PROFILES
 WHERE RESOURCE_TYPE = 'PASSWORD'
 ORDER BY PROFILE, RESOURCE_NAME;

-- 查询默认Profile密码策略
SELECT PROFILE,
       RESOURCE_NAME,
       LIMIT
  FROM DBA_PROFILES
 WHERE PROFILE = 'DEFAULT'
   AND RESOURCE_TYPE = 'PASSWORD'
 ORDER BY RESOURCE_NAME;

-- 密码策略项说明:
-- FAILED_LOGIN_ATTEMPTS: 最大失败登录次数
-- PASSWORD_LIFE_TIME:     密码有效期（天）
-- PASSWORD_REUSE_TIME:    密码重用间隔（天）
-- PASSWORD_REUSE_MAX:     密码重用次数
-- PASSWORD_LOCK_TIME:     账户锁定时间（天）
-- PASSWORD_GRACE_TIME:    密码宽限期（天）
-- PASSWORD_VERIFY_FUNCTION: 密码验证函数
```

## 检查密码验证函数

```sql
-- 检查密码验证函数是否启用
SELECT PROFILE,
       RESOURCE_NAME,
       LIMIT AS VERIFY_FUNCTION
  FROM DBA_PROFILES
 WHERE RESOURCE_NAME = 'PASSWORD_VERIFY_FUNCTION'
 ORDER BY PROFILE;

-- 检查是否存在自定义密码验证函数
SELECT OWNER,
       OBJECT_NAME,
       STATUS
  FROM DBA_OBJECTS
 WHERE OBJECT_TYPE = 'FUNCTION'
   AND OBJECT_NAME LIKE '%PASSWORD%VERIFY%'
 ORDER BY OWNER, OBJECT_NAME;
```

## 检查账户状态与过期

```sql
-- 查询账户状态（含过期信息）
SELECT USERNAME,
       ACCOUNT_STATUS,
       LOCK_DATE,
       EXPIRY_DATE,
       DEFAULT_TABLESPACE,
       PROFILE
  FROM DBA_USERS
 ORDER BY USERNAME;

-- 检查已过期账户
SELECT USERNAME,
       ACCOUNT_STATUS,
       EXPIRY_DATE
  FROM DBA_USERS
 WHERE ACCOUNT_STATUS LIKE '%EXPIRED%'
   OR EXPIRY_DATE < SYSDATE
 ORDER BY EXPIRY_DATE;

-- 检查已锁定账户
SELECT USERNAME,
       ACCOUNT_STATUS,
       LOCK_DATE
  FROM DBA_USERS
 WHERE ACCOUNT_STATUS LIKE '%LOCKED%'
 ORDER BY LOCK_DATE;
```

## 检查密码安全参数

```sql
-- 查询达梦密码相关系统参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('PWD_POLICY',
                     'ENABLE_LDAP',
                     'LDAP_HOST',
                     'ENABLE_ENCRYPT',
                     'SVR_ENCRYPT_NAME')
 ORDER BY PARA_NAME;

-- PWD_POLICY说明（位运算）:
-- 1: 禁用密码策略
-- 2: 密码长度>=设置的MIN_PWD_LEN
-- 4: 包含大写字母
-- 8: 包含小写字母
-- 16: 包含数字
-- 32: 包含特殊字符
-- 64: 不与用户名相同
-- 如: 63(2+4+8+16+32)表示长度+大小写+数字+特殊字符

-- 查询密码最小长度参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME = 'MIN_PWD_LEN';
```

## 检查默认账户与弱密码风险

```sql
-- 检查三权分立默认账户状态
SELECT USERNAME,
       ACCOUNT_STATUS,
       PROFILE
  FROM DBA_USERS
 WHERE USERNAME IN ('SYS', 'SYSDBA', 'SYSSSO', 'SYSAUDITOR');

-- 检查使用DEFAULT Profile的用户
SELECT USERNAME,
       ACCOUNT_STATUS,
       PROFILE
  FROM DBA_USERS
 WHERE PROFILE = 'DEFAULT'
 ORDER BY USERNAME;

-- 检查未设置密码策略的Profile（FAILED_LOGIN_ATTEMPTS = UNLIMITED）
SELECT PROFILE,
       RESOURCE_NAME,
       LIMIT
  FROM DBA_PROFILES
 WHERE RESOURCE_NAME = 'FAILED_LOGIN_ATTEMPTS'
   AND (LIMIT = 'UNLIMITED' OR LIMIT = 'DEFAULT')
 ORDER BY PROFILE;
```

## 密码安全检查清单

1. 确认PASSWORD_LIFE_TIME设置合理（建议90天）
2. 确认FAILED_LOGIN_ATTEMPTS设置合理（建议5-10次）
3. 确认PASSWORD_LOCK_TIME设置合理（建议1天）
4. 确认PWD_POLICY启用密码复杂度（建议63以上）
5. 确认MIN_PWD_LEN>=8
6. 确认无过期或锁定状态的异常账户
7. 确认三权分立账户密码已修改默认值
