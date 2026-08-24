---
name: "db-mysql-account-manage"
description: "MySQL账号生命周期管理（可控轻量变更）技能。单一职责：创建账号、合规密码重置、账号锁定/解锁、账号回收（DROP USER），全部可逆可回滚。适用场景：新业务账号开通、密码合规轮换、闲置/风险账号锁定、离职账号回收。禁用场景：不授予SUPER/FILE/GRANT OPTION等高危权限；不修改实例级参数；回收(DROP USER)前必须二次确认并保存SHOW GRANTS以便回滚重建；不调用其他Skill。"
version: "v1.0.0"
tags: db-security
params:
  - name: instance_host
    type: string
    required: true
    default: ""
    desc: 目标 MySQL 实例地址（host:port）
  - name: instance_port
    type: integer
    required: false
    default: 3306
    desc: MySQL 实例端口
  - name: account_op
    type: string
    required: true
    default: ""
    desc: 账号操作：create / reset_password / lock / unlock / drop
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 账号生命周期管理

> 单一职责：账号创建、密码合规重置、锁定/解锁、回收（DROP USER），全部可逆可回滚。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 创建合规账号、重置密码（符合密码策略）、锁定/解锁账号、回收账号；每项操作可回滚。

## 适用场景
- 新业务账号开通、密码合规轮换、闲置/风险账号锁定、离职账号回收。

## 禁用场景 / 安全边界
- 不授予 SUPER/FILE/GRANT OPTION 等高危权限；不修改实例级参数。
- 回收（DROP USER）前必须二次确认并保存 SHOW GRANTS 以便回滚重建。
- 不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化步骤）
1. 解析 account_op 与目标账号。
2. 执行变更前检查清单，记录回滚所需信息。
3. 执行低风险操作，验证后输出回滚命令。

## 变更前安全检查清单
- [ ] 确认目标账号与主机（host）范围，遵循最小化（避免 % 通配）。
- [ ] 创建/重置前确认密码符合 validate_password 策略。
- [ ] drop 前执行 `SHOW GRANTS FOR 'u'@'h';` 并保存，用于必要时重建。

## 账号创建（可逆：DROP USER）
```sql
-- 查看密码策略
SHOW VARIABLES LIKE 'validate_password%';
-- 创建业务账号（限定网段，非 %）
CREATE USER 'app_user'@'10.0.0.%' IDENTIFIED BY 'Str0ngP@ssw0rd!';
GRANT SELECT, INSERT, UPDATE, DELETE ON app_db.* TO 'app_user'@'10.0.0.%';
-- 验证
SHOW GRANTS FOR 'app_user'@'10.0.0.%';
-- 回滚
DROP USER 'app_user'@'10.0.0.%';
```

## 密码合规重置（可逆：再次重置）
```sql
ALTER USER 'app_user'@'10.0.0.%' IDENTIFIED BY 'NewStr0ngP@ssw0rd!';
-- 验证
SELECT user, host, password_last_changed FROM mysql.user WHERE user='app_user';
-- 回滚：重置回原密码（需已知原密码）
```

## 账号锁定 / 解锁（可逆）
```sql
ALTER USER 'old_user'@'%' ACCOUNT LOCK;
-- 验证
SELECT user, host, account_locked FROM mysql.user WHERE user='old_user';
-- 回滚
ALTER USER 'old_user'@'%' ACCOUNT UNLOCK;
```

## 账号回收 DROP USER（需二次确认，回滚=按保存的GRANTS重建）
```sql
-- 1) 二次确认并保存授权
SHOW GRANTS FOR 'leave_user'@'%';
-- 2) 回收
DROP USER 'leave_user'@'%';
-- 回滚：依据保存的 GRANTS 重建
-- CREATE USER 'leave_user'@'%' IDENTIFIED BY '...'; <逐项 GRANT ...>;
```

## 异常处理
- 操作失败捕获异常，提示检查权限与账号存在性，不向上抛出原始堆栈；失败回滚到变更前状态。

## 输出格式
- 结构化输出：操作类型 + 执行结果 + 验证 + 回滚命令。
