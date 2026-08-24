---
name: "db-kingbase-user-list"
description: "Kingbase账号权限列表查询技能。核心能力：列出全部角色/用户、登录权限、超级用户标识、角色成员关系、权限摘要概览。适用场景：账号盘点、权限概览、安全审计前置信息收集。禁用场景：不创建/修改/删除用户、不修改权限、不锁定或解锁账号。"
version: "v1.0.0"
tags:
  - "db-query"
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
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "限定数据库范围（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-27
---

# Kingbase 账号权限列表查询

> 以只读方式盘点 Kingbase 实例的账号与权限概览，用于账号核查与安全审计前置信息收集。本技能不修改任何账号或权限。

---

## 一、查询逻辑

1. 连接目标实例（连接失败则记录并跳过，不抛出原始异常栈）。
2. 通过如下 SQL 采集账号概览：

```sql
-- 角色/用户清单与属性
SELECT r.rolname                              AS username,
       r.rolcanlogin                          AS can_login,
       r.rolsuper                            AS is_superuser,
       r.rolcreaterole                       AS can_create_role,
       (SELECT string_agg(m.rolname, ',')
          FROM sys_auth_members am
          JOIN sys_roles m ON m.oid = am.amember
         WHERE am.roleid = r.oid)            AS member_of
FROM sys_roles r
WHERE r.rolcanlogin
ORDER BY r.rolname;
```

3. 输出账号名、是否可登录、是否超级用户、所属角色。

---

## 二、安全边界

- 仅查询系统目录视图，不执行 `CREATE/ALTER/DROP ROLE`、不修改权限。
- 不锁定/解锁账号、不重置密码。
- 不展开逐对象细粒度权限（如需逐对象审计请用 permission-scan）。

---

## 三、输出示例

```json
{
  "skill": "db-kingbase-user-list",
  "instance": "192.168.1.10:54321",
  "users": [
    {"username": "u_app", "can_login": true, "is_superuser": false, "member_of": "r_app_ro"},
    {"username": "system", "can_login": true, "is_superuser": true, "member_of": null}
  ],
  "safe": true
}
```
