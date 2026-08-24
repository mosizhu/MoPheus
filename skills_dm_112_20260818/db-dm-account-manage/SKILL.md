---


name: "db-dm-account-manage"
description: "达梦账号生命周期管理技能（可控轻量变更）。核心能力：创建账号、合规密码重置、账号锁定/解锁、账号回收（DROP USER），全部可逆可回滚。适用场景：新业务账号开通、密码合规轮换、闲置/风险账号锁定、离职账号回收。禁用场景：不授予SYSDBA等高危权限；不修改实例级参数；回收前必须二次确认并保存权限快照以便回滚重建。"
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
# 达梦 账号生命周期管理

对达梦数据库普通业务账号执行全生命周期管理：创建、密码重置、锁定/解锁、回收，所有操作可回滚。

## 核心能力
- 创建普通业务账号（CREATE USER + GRANT基础权限）
- 合规密码重置（ALTER USER IDENTIFIED BY，校验复杂度）
- 账号锁定/解锁（ALTER USER ACCOUNT LOCK/UNLOCK）
- 账号回收（DROP USER，回收前保存权限快照）
- 全流程可回滚，记录原状态

## 适用场景
- 新业务账号开通
- 密码合规轮换
- 闲置/风险账号锁定
- 离职账号回收

## 禁用场景
- 不授予SYSDBA/SYSOPER等DBA高危权限
- 不修改实例级参数
- 不重置SYS/SYSSSO等系统账号
- DROP USER前必须二次确认并保存SHOW GRANTS快照
- 仅限普通业务账号操作

## 变更前安全检查清单
1. 确认目标账号非系统账号（SYS/SYSSSO/SYSDBA）
2. 记录账号当前状态与权限快照
3. 确认密码符合复杂度策略
4. 确认表空间配额合理
5. 准备好回滚SQL语句

## 操作模板

```sql
-- ========== 1. 创建账号 ==========
-- 查询现有账号状态
SELECT USERNAME, ACCOUNT_STATUS, DEFAULT_TABLESPACE, CREATED
  FROM DBA_USERS
 WHERE USERNAME = UPPER('&username');

-- 创建账号（指定默认表空间与临时表空间）
CREATE USER &username IDENTIFIED BY "&password"
  DEFAULT TABLESPACE &ts_name
  TEMPORARY TABLESPACE TEMP;

-- 授予基础DML权限
GRANT CREATE SESSION TO &username;
GRANT SELECT, INSERT, UPDATE, DELETE ON &schema.&table TO &username;

-- ========== 2. 密码重置 ==========
-- 查询密码策略
SELECT * FROM DBA_PROFILES
 WHERE RESOURCE_NAME LIKE 'PASSWORD%' AND PROFILE = 'DEFAULT';

-- 重置密码
ALTER USER &username IDENTIFIED BY "&new_password";

-- ========== 3. 锁定/解锁 ==========
-- 查询账号状态
SELECT USERNAME, ACCOUNT_STATUS, LOCK_DATE
  FROM DBA_USERS WHERE USERNAME = UPPER('&username');

-- 锁定账号
ALTER USER &username ACCOUNT LOCK;

-- 解锁账号
ALTER USER &username ACCOUNT UNLOCK;

-- ========== 4. 回收账号 ==========
-- 回收前保存权限快照
SELECT GRANTEE, PRIVILEGE, TABLE_NAME, GRANTABLE
  FROM DBA_TAB_PRIVS WHERE GRANTEE = UPPER('&username');
SELECT GRANTEE, PRIVILEGE, ADMIN_OPTION
  FROM DBA_SYS_PRIVS WHERE GRANTEE = UPPER('&username');

-- 执行回收
DROP USER &username CASCADE;
```

## 回滚方案
```sql
-- 创建账号回滚: DROP USER &username CASCADE;
-- 密码重置回滚: ALTER USER &username IDENTIFIED BY "&old_password";
-- 锁定回滚: ALTER USER &username ACCOUNT UNLOCK;
-- 解锁回滚: ALTER USER &username ACCOUNT LOCK;
-- DROP USER回滚: 根据权限快照重建账号并重新授权
--   CREATE USER &username IDENTIFIED BY "&temp_pwd" DEFAULT TABLESPACE &ts;
--   GRANT CREATE SESSION TO &username;
--   GRANT < privileges from snapshot > TO &username;
```

## 输出格式
- 账号创建/修改结果：账号名、状态、权限列表
- 权限快照：GRANTEE、PRIVILEGE、TABLE_NAME
- 回滚语句：每步操作对应一条回滚SQL

## 异常处理
- ORA-01920: 用户名冲突 -> 检查是否已存在同名账号
- ORA-01045: 缺少CREATE SESSION权限 -> 补充GRANT CREATE SESSION
- ORA-01918: 用户不存在 -> 确认用户名大小写（达梦默认大写）
- ORA-28000: 账号已锁定 -> 先解锁再操作
