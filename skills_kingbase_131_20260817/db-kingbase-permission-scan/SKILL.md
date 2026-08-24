---
name: "db-kingbase-permission-scan"
description: "Kingbase账号权限与安全基线扫描技能。核心能力：查询用户列表与权限、弱密码检测、空密码/匿名用户检查、SSL配置状态、角色继承关系、安全基线合规检查。适用场景：账号权限审计、安全基线检查、权限越权筛查、合规检查。禁用场景：不删除用户、不修改密码、不修改权限。"
version: "v1.0.0"
tags:
  - "db-security"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
  - name: "username"
    type: "string"
    required: false
    default: ""
    desc: "指定用户名（可选，为空则检查全部）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 权限与安全基线扫描

> 负责Kingbase账号权限与安全基线的扫描：查询用户列表与权限、空密码/匿名用户检查、SSL配置状态、角色继承关系、安全基线合规检查。本技能以纯查询扫描为主，不执行任何账号/权限/配置变更。

---

## 一、推理框架：安全基线扫描链

```
用户需要安全审计/权限检查
    |
    v
[步骤1] 账号基线扫描
    | 空密码用户 → 标记为风险
    | 匿名用户 → 标记为风险
    | 超级用户过多 → 标记建议回收非必要权限
    v
[步骤2] 权限最小化扫描
    | 应用用户权限过大 → 标记建议按最小权限收窄
    | 角色继承链异常 → 标记建议优化
    v
[步骤3] 认证与SSL检查
    | 未启用SSL → 标记建议配置SSL连接
    v
[步骤4] 输出安全越权风险清单（不修改任何账号/权限/配置）
```

---

## 二、用户与权限查看

```sql
-- 查看所有角色
SELECT rolname, rolsuper, rolcreatedb, rolcreaterole, rolinherit, rolcanlogin, rolvaliduntil
FROM sys_roles
WHERE rolname NOT LIKE 'sys_%'
ORDER BY rolname;

-- 查看角色成员关系
SELECT r.rolname AS role, m.rolname AS member
FROM sys_auth_members am
JOIN sys_roles r ON am.roleid = r.oid
JOIN sys_roles m ON am.member = m.oid
ORDER BY r.rolname;

-- 查看指定用户权限
SELECT * FROM sys_authid WHERE rolname = '<username>';

-- 查看数据库级权限
SELECT datname, datacl FROM sys_database;
```

---

## 三、安全基线检查

```sql
-- 1. 检查空密码/可登录但无密码用户
SELECT rolname, rolcanlogin
FROM sys_roles
WHERE rolpassword IS NULL AND rolcanlogin = true;

-- 2. 检查超级用户
SELECT rolname FROM sys_roles WHERE rolsuper = true;

-- 3. 检查具有CREATEROLE权限的用户
SELECT rolname FROM sys_roles WHERE rolcreaterole = true;

-- 4. 检查具有CREATEDB权限的用户
SELECT rolname FROM sys_roles WHERE rolcreatedb = true;

-- 5. 检查密码过期设置
SELECT rolname, rolvaliduntil FROM sys_roles WHERE rolvaliduntil IS NOT NULL;

-- 6. 检查测试/演示账号
SELECT rolname FROM sys_roles WHERE rolname LIKE 'test%' OR rolname LIKE 'demo%';
```

---

## 四、SSL/TLS 状态查看

```sql
-- 查看SSL配置参数
SELECT name, setting, unit FROM sys_settings WHERE name LIKE '%ssl%';

-- 查看当前连接是否使用SSL
SELECT ssl, ssl_version, ssl_cipher, ssl_bits
FROM sys_stat_activity
WHERE pid = sys_backend_pid();
```

---

## 五、角色权限推理基线（仅供扫描结果对照，不执行）

| 角色类型 | 推荐权限 | 禁止权限 |
|---------|---------|---------|
| 应用账户 | CONNECT, USAGE, SELECT, INSERT, UPDATE, DELETE | SUPERUSER, CREATEDB, CREATEROLE |
| 运维查询账户 | CONNECT, USAGE, SELECT | INSERT, UPDATE, DELETE, DROP |
| 备份账户 | CONNECT, SELECT | DROP, DELETE |
| 复制账户 | REPLICATION | 其他所有权限 |

---

## 六、异常处理

- 若查询执行失败，捕获异常并提示用户检查实例连接与查看权限，不向上抛出原始堆栈信息。
- 本技能以纯查询扫描为主，仅呈现现有角色与权限，不执行任何账号/权限/配置变更。

---

> 适用场景：账号权限审计、安全基线检查、权限越权筛查、合规检查
