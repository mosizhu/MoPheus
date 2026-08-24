---
name: "db-mysql-user-list"
description: "MySQL账号权限列表只读查询技能。核心能力：列出全部用户账号、登录主机范围、认证插件、账号锁定状态、全局权限摘要、库级权限概览，支持按用户名过滤。适用场景：账号盘点、权限概览查看、安全审计前置信息收集、离职账号核查、账号生命周期管理前的现状摸底。禁用场景：不创建/修改/删除用户、不修改权限、不锁定或解锁账号、不展示密码哈希明文；仅查询mysql.user与information_schema权限视图，safe_level=query纯只读。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "username"
    type: "string"
    required: false
    default: ""
    desc: "指定用户名（可选，为空则列出全部用户）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-28"
---

# MySQL 账号权限列表查询

> 单一职责：只读查询 MySQL 账号列表与权限概览。轻量化、自包含、不依赖其他 Skill，不执行任何写操作。

## 核心能力
- 列出全部用户账号（user + host）、认证插件、账号锁定状态
- 查询全局权限摘要（SELECT/INSERT/UPDATE/DELETE/DDL/SUPER 等关键权限）
- 查询库级权限概览（按 schema 汇总授权情况）
- 支持按用户名过滤查询

## 适用场景
- 账号盘点与权限概览查看
- 安全审计前置信息收集
- 离职账号核查
- 账号生命周期管理前的现状摸底

## 禁用场景 / 安全边界
- 不创建/修改/删除用户、不修改权限、不锁定或解锁账号
- 不展示密码哈希明文（authentication_string 仅显示是否为空）
- 仅查询 mysql.user 与 information_schema 权限视图
- 自包含、单一职责，仅按需手动触发，单次执行耗时 ≤3s

## 执行逻辑

### 1. 用户账号列表（全量或按用户名过滤）
```sql
-- 全部用户账号基础信息
SELECT
    user,
    host,
    plugin                          AS auth_plugin,
    account_locked                  AS is_locked,
    password_expired                AS is_pwd_expired,
    password_last_changed,
    CASE WHEN authentication_string != '' THEN 'YES' ELSE 'NO' END AS has_password
FROM mysql.user
WHERE (? = '' OR user = ?)
ORDER BY user, host;
```

### 2. 全局权限摘要（关键权限矩阵）
```sql
-- 关键全局权限概览
SELECT
    user,
    host,
    Select_priv                     AS can_select,
    Insert_priv                     AS can_insert,
    Update_priv                     AS can_update,
    Delete_priv                     AS can_delete,
    Create_priv                     AS can_create,
    Drop_priv                       AS can_drop,
    Alter_priv                      AS can_alter,
    Super_priv                      AS has_super,
    Grant_priv                      AS can_grant,
    File_priv                       AS has_file,
    Process_priv                    AS can_process,
    Reload_priv                     AS can_reload,
    Shutdown_priv                   AS can_shutdown
FROM mysql.user
WHERE (? = '' OR user = ?)
ORDER BY user, host;
```

### 3. 库级权限概览
```sql
-- 按用户+库汇总的授权情况
SELECT
    grantee,
    table_schema                    AS db_name,
    GROUP_CONCAT(DISTINCT privilege_type ORDER BY privilege_type) AS privileges
FROM information_schema.schema_privileges
GROUP BY grantee, table_schema
ORDER BY grantee, table_schema;
```

### 4. 账号连接统计（可选辅助信息）
```sql
-- 各账号当前连接数
SELECT
    user,
    host,
    COUNT(*)                        AS current_connections
FROM information_schema.processlist
GROUP BY user, host
ORDER BY current_connections DESC;
```

## 输出格式
```text
# MySQL 账号权限列表

> 实例: {instance_host}:{instance_port} | 时间: {timestamp}
> 概览: 共 N 个账号 | 锁定 X 个 | 过期 Y 个 | 有SUPER权限 Z 个

## 账号基础信息
| user | host | 认证插件 | 锁定 | 密码过期 | 密码最后修改 |
|------|------|---------|------|---------|-------------|
| root | localhost | caching_sha2_password | NO | NO | 2026-01-01 |
| app_user | 10.0.0.% | mysql_native_password | NO | NO | 2026-06-15 |

## 全局权限摘要
| user | host | SELECT | INSERT | UPDATE | DELETE | SUPER | GRANT |
|------|------|--------|--------|--------|--------|-------|-------|
| root | localhost | Y | Y | Y | Y | Y | Y |
| app_user | 10.0.0.% | Y | Y | Y | Y | N | N |

## 库级权限概览
| 账号 | 数据库 | 权限 |
|------|--------|------|
| app_user@10.0.0.% | app_db | DELETE, INSERT, SELECT, UPDATE |
```

## 结果验证
- 查询结果自动校验：账号总数 = 基础信息数 = 权限摘要数
- 确认锁定账号和过期账号在结果中正确标注
- 库级权限汇总与全局权限交叉验证一致性

## 异常处理
- 单条查询失败不影响整体，标记该维度异常后继续其余查询
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈
- 本技能仅做只读查询，不执行任何 DDL/DML，单次执行耗时 ≤3s
