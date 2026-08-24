---
name: "db-mysql-login-lock-policy"
description: "MySQL登录失败锁定策略配置与检查（轻量可控变更）技能。单一职责：检查并配置账号级登录失败自动锁定策略（FAILED_LOGIN_ATTEMPTS与PASSWORD_LOCK_TIME），满足等保2.0身份鉴别-登录失败处理要求，防范暴力破解。适用场景：等保2.0身份鉴别项整改、防暴力破解加固、账号锁定策略统一配置。禁用场景：不手动锁定/解锁单个账号（移交db-mysql-account-manage）；不重置密码；变更仅限ALTER USER设置FAILED_LOGIN_ATTEMPTS/PASSWORD_LOCK_TIME，必须可回滚（记录变更前策略）；不调用其他Skill。"
version: "v1.0.0"
tags: "db-security"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "target_user"
    type: "string"
    required: false
    default: ""
    desc: "目标账号（user@host，可选；不传则检查全部账号当前锁定策略）"
  - name: "max_attempts"
    type: "integer"
    required: false
    default: 5
    desc: "允许的最大连续登录失败次数（FAILED_LOGIN_ATTEMPTS）"
  - name: "lock_hours"
    type: "integer"
    required: false
    default: 1
    desc: "锁定持续时间（小时，PASSWORD_LOCK_TIME）；0表示锁定至手动解锁"
support_db: "mysql"
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 登录失败锁定策略配置

> 单一职责：检查并配置账号级登录失败自动锁定策略（FAILED_LOGIN_ATTEMPTS / PASSWORD_LOCK_TIME），满足等保 2.0 身份鉴别—登录失败处理要求。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 检查账号当前锁定策略；按需配置 FAILED_LOGIN_ATTEMPTS 与 PASSWORD_LOCK_TIME；变更全部可回滚。

## 适用场景
- 等保 2.0 三级身份鉴别项整改（登录失败处理）
- 防暴力破解加固、账号锁定策略统一配置
- 新实例上线前账号安全基线配置

## 禁用场景 / 安全边界
- 不手动锁定/解锁单个账号（移交 db-mysql-account-manage）
- 不重置账号密码
- 变更仅限 ALTER USER 设置 FAILED_LOGIN_ATTEMPTS / PASSWORD_LOCK_TIME，必须可回滚
- 不调用其他 Skill；仅按需手动触发

## 执行逻辑（轻量化步骤）
1. 检查账号当前锁定策略（mysql.user 的 FAILED_LOGIN_ATTEMPTS、PASSWORD_LOCK_TIME）
2. （可选整改）按核查清单使用 ALTER USER 配置，验证后输出前后对照与回滚命令

## 一、当前锁定策略检查（只读，MySQL 8.0+）
```sql
SELECT user, host,
       FAILED_LOGIN_ATTEMPTS,
       PASSWORD_LOCK_TIME
FROM mysql.user
WHERE user NOT LIKE 'mysql.%'
ORDER BY user, host;
-- 注：FAILED_LOGIN_ATTEMPTS/PASSWORD_LOCK_TIME 为 MySQL 8.0 引入；5.7 不支持，需提示评估升级
```

## 二、标准化轻量变更能力（可回滚）

### 变更前安全检查清单
- [ ] 确认实例为 MySQL 8.0+（该特性 8.0 引入）
- [ ] 记录变更前账号的 FAILED_LOGIN_ATTEMPTS / PASSWORD_LOCK_TIME 原值（用于回滚）
- [ ] 确认锁定阈值不过严（避免误锁合法业务账号导致中断）
- [ ] 变更后验证策略生效

### 配置登录失败锁定策略（可逆）
```sql
-- 整改：连续失败 5 次锁定 1 小时
ALTER USER 'app_user'@'10.%'
  FAILED_LOGIN_ATTEMPTS 5
  PASSWORD_LOCK_TIME 1;
-- 验证
SELECT user, host, FAILED_LOGIN_ATTEMPTS, PASSWORD_LOCK_TIME
FROM mysql.user WHERE user='app_user';
-- 回滚：恢复变更前原值
ALTER USER 'app_user'@'10.%'
  FAILED_LOGIN_ATTEMPTS <原值>
  PASSWORD_LOCK_TIME <原值>;
```

## 异常处理
- 若实例为 5.7 不支持该特性，提示评估升级至 8.0（策略归版本升级专项），不代执行
- 变更失败捕获异常，提示检查权限，不向上抛出原始堆栈；失败回滚到变更前状态

## 输出格式
- 结构化输出：变更前策略 + 执行操作 + 变更后策略 + 回滚命令 + 合规结论
