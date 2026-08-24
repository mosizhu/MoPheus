---
name: "db-mysql-user-readonly-create"
description: "MySQL只读运维账号快速创建技能（可控轻量变更）。核心能力：创建仅具SELECT权限的运维账号（监控/审计/第三方只读接入），默认无写权限、无DDL权限、无SUPER权限，限定来源主机范围，内置密码策略校验。适用场景：监控系统只读账号开通、审计账号开通、第三方只读数据接入、数据分析只读账号。禁用场景：不赋予SUPER/FILE/GRANT OPTION等高危权限、不授予INSERT/UPDATE/DELETE/DDL权限、不修改或删除已有账号、不创建DML账号（归db-mysql-account-manage）；仅创建SELECT-only只读账号，变更前记录操作日志以支持回滚。"
version: "v1.0.0"
tags: db-security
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
  - name: "username"
    type: "string"
    required: true
    default: ""
    desc: "只读账号用户名（如 monitor_user / audit_reader / bi_ro_user）"
  - name: "host_pattern"
    type: "string"
    required: true
    default: ""
    desc: "允许登录的主机范围（如 10.0.0.% / 192.168.1.0/24%，禁止使用 % 全通配）"
  - name: "password"
    type: "string"
    required: true
    default: ""
    desc: "账号密码（需符合validate_password策略，建议含大小写+数字+特殊字符，≥12位）"
  - name: "grant_database"
    type: "string"
    required: false
    default: "*"
    desc: "授权访问的数据库（如 app_db），默认*表示全部库；建议指定具体库以遵循最小权限"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-28"
---

# MySQL 只读运维账号快速创建

> 单一职责：创建仅具 SELECT 权限的只读运维账号。固化最小权限模板（SELECT-only），默认无写/DDL/SUPER权限，限定来源主机。自包含、不依赖其他 Skill。

## 核心能力
- 创建仅具 SELECT 权限的只读运维账号
- 固化最小权限模板：SELECT-only，无 INSERT/UPDATE/DELETE/DDL/SUPER
- 限定来源主机范围（禁止 % 全通配）
- 内置密码策略校验（validate_password）

## 适用场景
- 监控系统只读账号开通（如 Prometheus exporter 账号）
- 审计账号开通（只读查看数据）
- 第三方只读数据接入（如 BI 工具只读查询）
- 数据分析只读账号（只查不改）

## 禁用场景 / 安全边界
- 不赋予 SUPER / FILE / GRANT OPTION / RELOAD / SHUTDOWN 等高危权限
- 不授予 INSERT / UPDATE / DELETE / CREATE / DROP / ALTER 等 DML/DDL 权限
- 不修改或删除已有账号
- 不创建 DML 账号（DML 账号创建归 db-mysql-account-manage）
- 禁止使用 % 全通配主机（必须指定网段或具体IP）
- 仅按需手动触发，单次执行耗时 ≤3s

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SHOW STATUS LIKE 'Uptime'` | Uptime > 0 |
| 密码策略 | `SHOW VARIABLES LIKE 'validate_password%';` | 密码符合策略 |
| 主机范围 | 检查 host_pattern 不为 '%' | 非 % 全通配 |
| 账号不存在 | `SELECT user, host FROM mysql.user WHERE user='<username>' AND host='<host_pattern>';` | 账号不存在（避免重复创建） |
| 授权库存在 | `SHOW DATABASES LIKE '<grant_database>';` | 数据库存在（如非 *） |

## 执行逻辑

### 创建只读账号
```sql
-- 1. 查看密码策略（确保密码合规）
SHOW VARIABLES LIKE 'validate_password%';

-- 2. 创建账号（限定主机范围，非 % 通配）
CREATE USER 'monitor_user'@'10.0.0.%' IDENTIFIED BY 'Str0ngR@ad0nly!';

-- 3. 授予只读权限（SELECT-only，无DML/DDL/SUPER）
-- 全库只读
GRANT SELECT ON *.* TO 'monitor_user'@'10.0.0.%';
-- 或指定库只读
-- GRANT SELECT ON app_db.* TO 'monitor_user'@'10.0.0.%';

-- 4. 验证权限
SHOW GRANTS FOR 'monitor_user'@'10.0.0.%';
```

### 回滚
```sql
-- 回滚：删除创建的只读账号
DROP USER 'monitor_user'@'10.0.0.%';
-- 验证已删除
SELECT user, host FROM mysql.user WHERE user='monitor_user';
```

## 只读账号权限模板

| 权限 | 是否授予 | 说明 |
|------|---------|------|
| SELECT | ✓ | 只读查询 |
| INSERT | ✗ | 禁止写入 |
| UPDATE | ✗ | 禁止修改 |
| DELETE | ✗ | 禁止删除 |
| CREATE | ✗ | 禁止建表 |
| DROP | ✗ | 禁止删表 |
| ALTER | ✗ | 禁止改表 |
| SUPER | ✗ | 禁止超级权限 |
| FILE | ✗ | 禁止文件操作 |
| GRANT OPTION | ✗ | 禁止授权 |
| PROCESS | ✗ | 禁止查看进程（按需单独授予） |
| REPLICATION CLIENT | 可选 | 监控场景可加（查看主从状态） |

## 异常处理
- 密码不符合策略时拒绝创建，提示密码要求
- 账号已存在时拒绝创建，提示已存在
- host_pattern 为 '%' 时拒绝创建，提示需指定网段
- 操作失败捕获异常，提示检查权限，不向上抛出原始堆栈

## 输出格式
- 结构化输出：账号信息 + 授予权限 + 验证结果 + 回滚命令
