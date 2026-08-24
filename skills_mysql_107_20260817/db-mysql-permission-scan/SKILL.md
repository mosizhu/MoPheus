---
name: "db-mysql-permission-scan"
description: "MySQL账号权限与安全基线的纯只读扫描技能。核心能力：查询账号列表与权限、空密码/匿名用户/远程root检查、旧认证插件检查、超级权限与权限过大账户筛查、最小权限基线对照，输出越权风险清单。适用场景：账号权限审计、安全基线检查、权限越权筛查、合规预检。禁用场景：不创建/删除账号、不重置密码、不锁定解锁账号（移交 db-mysql-account-manage）；不检查/配置 SSL（移交 db-mysql-ssl-check）；不查看/修改审计日志配置（移交 db-mysql-log-audit-show）；不执行任何写操作（safe_level=query，纯扫描）。"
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

# MySQL 权限越权扫描

> 单一职责：对 MySQL 账号权限与安全基线执行纯只读扫描，识别越权与高危风险，不执行任何写操作。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 扫描账号权限分配，对照最小权限基线，输出越权/高危风险清单与整改建议（仅建议，不执行）。

## 适用场景
- 账号权限审计、安全基线检查、权限越权筛查、合规预检。

## 禁用场景 / 安全边界
- 不创建/删除账号、不重置密码、不锁定解锁账号（移交 db-mysql-account-manage）。
- 不检查/配置 SSL/TLS（移交 db-mysql-ssl-check）；不查看/修改审计日志配置（移交 db-mysql-log-audit-show）。
- 不执行任何写操作；仅只读查询；不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化只读步骤）
1. 账号基线扫描：空密码、匿名用户、远程 root、旧认证插件、超级权限账户、测试/演示账号。
2. 权限最小化扫描：应用用户权限过大、SUPER/GRANT/FILE 等非必要高危权限。
3. 对照最小权限角色基线，标注风险等级与整改建议（仅建议，不执行）。
4. 结构化输出越权风险清单。

## 账号与权限查看
```sql
-- 查看所有用户
SELECT user, host, plugin, authentication_string FROM mysql.user;

-- 查看指定用户权限
SHOW GRANTS FOR '<username>'@'<host>';

-- 查看所有用户权限汇总
SELECT user, host,
    Select_priv, Insert_priv, Update_priv, Delete_priv,
    Create_priv, Drop_priv, Grant_priv, Super_priv, File_priv
FROM mysql.user;
```

## 安全基线检查
```sql
-- 1. 空密码用户
SELECT user, host FROM mysql.user WHERE authentication_string = '' OR authentication_string IS NULL;

-- 2. 匿名用户
SELECT user, host FROM mysql.user WHERE user = '';

-- 3. 远程 root
SELECT user, host FROM mysql.user WHERE user = 'root' AND host NOT IN ('localhost', '127.0.0.1', '::1');

-- 4. 旧认证插件（建议迁移 caching_sha2_password）
SELECT user, host, plugin FROM mysql.user WHERE plugin = 'mysql_native_password';

-- 5. 超级权限账户
SELECT user, host FROM mysql.user WHERE Super_priv = 'Y';

-- 6. 测试/演示账号
SELECT user, host FROM mysql.user WHERE user LIKE 'test%' OR user LIKE 'demo%';

-- 7. 密码过期策略
SHOW VARIABLES LIKE 'default_password_lifetime';
```

## 最小权限角色基线（仅供扫描对照，不执行）
| 角色类型 | 推荐权限 | 禁止权限 |
|---------|---------|---------|
| 应用账户 | SELECT, INSERT, UPDATE, DELETE | SUPER, GRANT, FILE |
| 只读账户 | SELECT | INSERT, UPDATE, DELETE, DROP |
| 备份账户 | SELECT, RELOAD, LOCK TABLES, REPLICATION CLIENT | DROP, DELETE |
| 复制账户 | REPLICATION SLAVE | 其他所有权限 |

## 异常处理
- 查询失败时捕获异常，提示检查实例连接与查看权限，不向上抛出原始堆栈。

## 输出格式
- 结构化输出：扫描汇总 + 风险清单（风险项 / 等级 / 整改建议）。
