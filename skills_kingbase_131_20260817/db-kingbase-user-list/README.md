# db-kingbase-user-list 使用说明

## 能力简介
以只读方式盘点 Kingbase 实例的账号与权限概览（账号名、是否可登录、是否超级用户、所属角色），用于账号核查与安全审计前置信息收集。本技能不修改任何账号或权限。

## 适用场景
- 账号盘点与权限概览
- 安全审计/等保测评前置信息收集
- 离职/新增账号前后的账号清单核对

## 触发话术
- “列出数据库里所有能登录的账号”
- “哪些账号是超级用户”
- “帮我盘一下实例的账号权限概览”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| database_name | string | 否 | 空 | 限定数据库范围（可选） |

## 输出示例
```json
{
  "skill": "db-kingbase-user-list",
  "instance": "192.168.1.10:54321",
  "users": [
    {"username": "u_app", "can_login": true, "is_superuser": false, "member_of": "r_app_ro"}
  ],
  "safe": true
}
```

## 安全边界
- 仅查询系统目录视图，不执行 CREATE/ALTER/DROP ROLE、不修改权限。
- 不锁定/解锁账号、不重置密码。
- 不展开逐对象细粒度权限（逐对象审计请用 permission-scan）。

## 禁用场景
- 不创建/修改/删除用户
- 不修改任何权限（GRANT/REVOKE）
- 不锁定或解锁账号、不重置密码

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
