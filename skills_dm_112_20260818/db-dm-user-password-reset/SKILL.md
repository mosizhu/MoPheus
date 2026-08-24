---


name: "db-dm-user-password-reset"
description: "达梦普通账号密码合规重置技能（可控轻量变更）。核心能力：ALTER USER IDENTIFIED BY合规重置密码，校验密码复杂度与过期策略。适用场景：普通账号密码过期重置、密码遗忘重置。禁用场景：不重置SYS等系统账号、不修改账号权限、不锁定或解锁账号。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 普通账号密码合规重置

按密码策略合规重置达梦普通账号密码，校验密码复杂度与过期策略，可回滚。

## 核心能力
- 查询密码策略配置（DBA_PROFILES）
- 合规重置普通账号密码（ALTER USER IDENTIFIED BY）
- 校验密码复杂度
- 自动记录状态并生成回滚语句

## 适用场景
- 普通账号密码过期重置
- 普通账号密码遗忘重置
- 密码合规轮换
- 安全审计后密码整改

## 禁用场景
- 不重置SYS/SYSDBA/SYSSSO等系统账号
- 不修改账号权限
- 不锁定或解锁账号
- 不修改密码策略配置
- 仅限普通账号密码重置

## 变更前安全检查清单
1. 确认目标账号非系统账号
2. 查询密码策略配置（密码长度/复杂度/过期时间）
3. 确认新密码符合复杂度要求
4. 确认账号无活跃事务
5. 准备回滚SQL语句（旧密码需安全保存）

## 操作模板

```sql
-- ========== 1. 查询密码策略 ==========
SELECT PROFILE, RESOURCE_NAME, LIMIT
  FROM DBA_PROFILES
 WHERE RESOURCE_NAME LIKE 'PASSWORD%'
   AND PROFILE = 'DEFAULT';

-- 查询密码验证函数
SELECT PROFILE, RESOURCE_NAME, LIMIT
  FROM DBA_PROFILES
 WHERE RESOURCE_NAME = 'PASSWORD_VERIFY_FUNCTION';

-- ========== 2. 查询账号状态 ==========
SELECT USERNAME, ACCOUNT_STATUS, EXPIRY_DATE, LOCK_DATE, PROFILE
  FROM DBA_USERS
 WHERE USERNAME = UPPER('&username');

-- ========== 3. 密码重置 ==========
-- 记录原状态
SELECT USERNAME, ACCOUNT_STATUS AS OLD_STATUS, EXPIRY_DATE AS OLD_EXPIRY
  FROM DBA_USERS WHERE USERNAME = UPPER('&username');

-- 重置密码（新密码需符合密码策略）
ALTER USER &username IDENTIFIED BY "&new_password";

-- ========== 4. 密码重置并解除过期状态 ==========
-- 如果账号已过期，重置密码后自动解锁
ALTER USER &username IDENTIFIED BY "&new_password" ACCOUNT UNLOCK;

-- ========== 5. 验证密码重置 ==========
SELECT USERNAME, ACCOUNT_STATUS, EXPIRY_DATE
  FROM DBA_USERS WHERE USERNAME = UPPER('&username');

-- ========== 6. 密码复杂度检查建议 ==========
-- 检查密码策略要求
SELECT RESOURCE_NAME, LIMIT
  FROM DBA_PROFILES
 WHERE PROFILE = 'DEFAULT'
   AND RESOURCE_NAME IN ('PASSWORD_LIFE_TIME',
    'PASSWORD_REUSE_TIME','PASSWORD_REUSE_MAX',
    'FAILED_LOGIN_ATTEMPTS','PASSWORD_LOCK_TIME',
    'PASSWORD_GRACE_TIME','PASSWORD_VERIFY_FUNCTION');
```

## 回滚方案
```sql
-- 密码重置回滚（需旧密码）:
-- ALTER USER &username IDENTIFIED BY "&old_password";
-- 注意: 如果密码策略设置了PASSWORD_REUSE_TIME/PASSWORD_REUSE_MAX，
--       可能无法重用旧密码，需联系DBA处理
```

## 输出格式
- 密码策略报告：PASSWORD_LIFE_TIME、FAILED_LOGIN_ATTEMPTS等
- 变更前状态：USERNAME、ACCOUNT_STATUS、EXPIRY_DATE
- 变更后状态：确认ACCOUNT_STATUS为OPEN
- 回滚语句：ALTER USER旧密码重置SQL

## 异常处理
- ORA-28003: 密码不符合复杂度 -> 使用包含大小写字母/数字/特殊字符的密码
- ORA-28008: 密码不能重用 -> 密码策略禁止重用，使用新密码
- ORA-01918: 用户不存在 -> 检查用户名大小写
- 系统账号 -> 拒绝操作，提示走变更工单
