# db-dm-permission-scan

## 能力简介
达梦账号权限与安全基线扫描技能。核心能力：查询DBA_SYS_PRIVS、DBA_TAB_PRIVS、DBA_ROLE_PRIVS、DBA_USERS，检查SYSDBA访问、过度授权账户、PUBLIC角色授予、DBA角色分配、三权分立合规。适用场景：账号权限审计、安全基线检查、权限越权筛查、合规预检。禁用场景：不创建/删除账号、不修改权限、不锁定解锁账号。

## 适用场景
账号权限审计、安全基线检查、权限越权筛查、合规预检。

## 触发话术
- 「请对达梦实例执行达梦账号权限与安全基线扫描技能。核心能力：查询DBA_SYS」
- 「帮我做达梦账号权限与安全基线扫描技能。核心能力：查询DBA_SYS，实例地址 host:port」
- 「db-dm-permission-scan：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-permission-scan",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不创建/删除账号、不修改权限、不锁定解锁账号。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
