# db-dm-user-list

## 能力简介
达梦用户列表查询技能。核心能力：查询DBA_USERS、DBA_ROLES、DBA_ROLE_PRIVS，列出所有用户、账户状态（OPEN/LOCKED/EXPIRED）、默认表空间、角色成员关系。适用场景：账号盘点、权限概览、安全审计前置信息收集、离职账号核查。禁用场景：不创建/修改/删除用户、不修改权限、不锁定或解锁账号。

## 适用场景
账号盘点、权限概览、安全审计前置信息收集、离职账号核查。

## 触发话术
- 「请对达梦实例执行达梦用户列表查询技能。核心能力：查询DBA_USERS、DB」
- 「帮我做达梦用户列表查询技能。核心能力：查询DBA_USERS、DB，实例地址 host:port」
- 「db-dm-user-list：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-user-list",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不创建/修改/删除用户、不修改权限、不锁定或解锁账号。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
