---
name: "db-mysql-password-check"
description: "MySQL密码策略与弱密码检测（纯只读）技能。核心能力：查询密码策略配置、检测弱密码账号、检查密码过期、发现空密码与匿名用户。适用场景：密码安全审计、弱密码筛查、合规检查、密码策略评估。禁用场景：不修改密码、不修改密码策略、不锁定账号、不创建/删除用户（safe_level=query，仅只读查询，不执行任何写操作）。"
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
  - name: username
    type: string
    required: false
    default: ""
    desc: 指定用户名（可选，为空则检查全部）
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 密码策略与弱密码检测

> 单一职责：对 MySQL 密码安全执行纯只读审计，识别弱密码、空密码、匿名用户与过期账号。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 查询密码策略配置，检测弱密码/空密码/匿名用户，检查密码过期，输出密码安全审计报告。

## 适用场景
- 密码安全审计、弱密码筛查、合规检查、密码策略评估。

## 禁用场景 / 安全边界
- 不修改密码、不修改密码策略、不锁定账号、不创建/删除用户。
- 仅只读查询；不执行任何写操作；不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化只读步骤）
1. 查询密码策略（validate_password 系列、default_password_lifetime）。
2. 检测弱密码/空密码账号与匿名用户。
3. 检查密码过期账号与长期未改密账号。
4. 结构化输出密码安全审计报告。

## 密码策略配置查询
```sql
-- MySQL 8.0
SHOW VARIABLES LIKE 'validate_password%';
-- MySQL 5.7
SHOW VARIABLES LIKE 'validate_password_policy';
SHOW VARIABLES LIKE 'validate_password_length';
SHOW VARIABLES LIKE 'default_password_lifetime';
```

## 弱密码与空密码检测
```sql
-- MySQL 8.0
SELECT user, host, plugin, password_last_changed,
    CASE
        WHEN authentication_string = '' THEN '空密码'
        WHEN LENGTH(authentication_string) < 40 THEN '可能弱密码'
        ELSE '正常'
    END AS password_status
FROM mysql.user
WHERE user NOT LIKE 'mysql.%'
ORDER BY password_status DESC, user;

-- 匿名用户
SELECT user, host, plugin FROM mysql.user WHERE user = '';
-- 常见弱名账号
SELECT user, host FROM mysql.user WHERE user IN ('test','admin','root','user','demo','guest');
```

## 密码过期检查
```sql
SELECT user, host, password_expired, password_last_changed, password_lifetime,
    CASE
        WHEN password_expired = 'Y' THEN '已过期'
        WHEN password_lifetime IS NOT NULL AND DATEDIFF(NOW(), password_last_changed) > password_lifetime THEN '已过期'
        WHEN password_lifetime IS NULL AND @@global.default_password_lifetime > 0
             AND DATEDIFF(NOW(), password_last_changed) > @@global.default_password_lifetime THEN '已过期'
        ELSE '正常'
    END AS expired_status
FROM mysql.user
WHERE user NOT LIKE 'mysql.%'
ORDER BY expired_status DESC;
```

## 异常处理
- 查询失败时捕获异常，提示检查实例连接与查看权限，不向上抛出原始堆栈。

## 输出格式
- 结构化输出：密码策略配置 + 弱密码/空密码/匿名用户清单 + 过期账号清单 + 风险等级。
