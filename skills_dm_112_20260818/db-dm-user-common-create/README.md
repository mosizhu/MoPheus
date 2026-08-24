# db-dm-user-common-create

## 能力简介
达梦普通业务账号创建技能。核心能力：CREATE USER + GRANT SELECT/INSERT/UPDATE/DELETE，无DDL权限、无SYSDBA。包含表空间配额、Profile分配、回滚方案。适用场景：新业务接入账号开通、应用服务账号创建。禁用场景：不赋予SYSDBA/SYSOPER等高危权限、不赋予DROP DATABASE等高危权限、不修改或删除已有账号。

## 适用场景
新业务接入账号开通、应用服务账号创建。

## 触发话术
- 「请对达梦实例执行达梦普通业务账号创建技能。核心能力：CREATE USER 」
- 「帮我做达梦普通业务账号创建技能。核心能力：CREATE USER ，实例地址 host:port」
- 「db-dm-user-common-create：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-user-common-create",
  "instance": "<instance_host>:<instance_port>",
  "action": "<操作描述>",
  "affected": "<影响对象>",
  "rollback": "<回滚方式>",
  "status": "success"
}
```

## 安全边界
可控轻量变更（modify）：仅开放低风险常规运维操作，必须二次确认、可回滚、全程留痕；严禁破坏性高危操作。

## 禁用场景
不赋予SYSDBA/SYSOPER等高危权限、不赋予DROP DATABASE等高危权限、不修改或删除已有账号。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
