---


name: "db-dm-user-disable-switch"
description: "达梦闲置账号启用/禁用切换技能（可控轻量变更）。核心能力：对普通闲置账号执行ACCOUNT LOCK/UNLOCK切换，不删除账号，自动记录原值并生成回滚。适用场景：离职/闲置账号禁用、临时启用账号。禁用场景：不删除账号、不修改密码、不处理SYS等系统账号。"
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
# 达梦 闲置账号启用/禁用切换

对达梦数据库普通闲置账号执行锁定/解锁切换，不删除账号，可回滚。

## 核心能力
- 查询账号当前状态（OPEN/LOCKED/EXPIRED）
- 锁定闲置账号（ALTER USER ACCOUNT LOCK）
- 解锁账号（ALTER USER ACCOUNT UNLOCK）
- 自动记录原状态并生成回滚语句

## 适用场景
- 离职/闲置账号禁用
- 临时启用账号
- 安全审计后账号处理
- 定期闲置账号核查

## 禁用场景
- 不删除账号
- 不修改密码
- 不处理SYS/SYSDBA等系统账号
- 不修改账号权限
- 变更前必须记录原状态

## 变更前安全检查清单
1. 确认目标账号非系统账号（SYS/SYSDBA/SYSSSO）
2. 记录账号当前状态（ACCOUNT_STATUS）
3. 确认账号无活跃会话
4. 通知账号使用方
5. 准备回滚SQL语句

## 操作模板

```sql
-- ========== 1. 查询账号当前状态 ==========
SELECT USERNAME,
       ACCOUNT_STATUS,
       LOCK_DATE,
       EXPIRY_DATE,
       DEFAULT_TABLESPACE,
       CREATED
  FROM DBA_USERS
 WHERE USERNAME = UPPER('&username');

-- 查询所有非系统账号状态
SELECT USERNAME, ACCOUNT_STATUS, LOCK_DATE, CREATED
  FROM DBA_USERS
 WHERE USERNAME NOT IN ('SYS','SYSTEM','SYSDBA','SYSSSO','CTISYS')
 ORDER BY CREATED;

-- ========== 2. 检查账号活跃会话 ==========
SELECT SESS_ID, USERNAME, STATE, CREATE_TIME, SQL_TEXT
  FROM V$SESSIONS
 WHERE USERNAME = UPPER('&username');

-- ========== 3. 锁定账号 ==========
-- 记录原状态
SELECT USERNAME, ACCOUNT_STATUS AS OLD_STATUS
  FROM DBA_USERS WHERE USERNAME = UPPER('&username');

-- 执行锁定
ALTER USER &username ACCOUNT LOCK;

-- ========== 4. 解锁账号 ==========
-- 记录原状态
SELECT USERNAME, ACCOUNT_STATUS AS OLD_STATUS
  FROM DBA_USERS WHERE USERNAME = UPPER('&username');

-- 执行解锁
ALTER USER &username ACCOUNT UNLOCK;

-- ========== 5. 验证变更 ==========
SELECT USERNAME, ACCOUNT_STATUS, LOCK_DATE
  FROM DBA_USERS WHERE USERNAME = UPPER('&username');
```

## 回滚方案
```sql
-- 锁定回滚: ALTER USER &username ACCOUNT UNLOCK;
-- 解锁回滚: ALTER USER &username ACCOUNT LOCK;
-- 原状态参考: 变更前记录的ACCOUNT_STATUS
```

## 输出格式
- 变更前状态：USERNAME、ACCOUNT_STATUS原值
- 变更后状态：USERNAME、ACCOUNT_STATUS新值
- 验证结果：LOCK_DATE确认
- 回滚语句：反向操作SQL

## 异常处理
- ORA-01943: 账号已锁定 -> 无需重复锁定
- ORA-01944: 账号未锁定 -> 无需解锁
- 账号有活跃会话 -> 先通知用户断开连接或KILL会话后再锁定
- 系统账号 -> 拒绝操作，提示走变更工单
