# db-dm-permission-design

## 能力简介
达梦三权分立权限设计技能。核心能力：设计三权分立角色（DBA/SSA/AUDITOR）、CREATE ROLE、GRANT/REVOKE、Schema级权限、Oracle兼容角色映射。适用场景：新业务上线权限规划、最小权限整改、角色矩阵设计、三权分立合规整改。禁用场景：不直接修改用户账户生命周期、不授予SYSDBA等高危权限、变更可回滚。

## 适用场景
新业务上线权限规划、最小权限整改、角色矩阵设计、三权分立合规整改。

## 触发话术
- 「请对达梦实例执行达梦三权分立权限设计技能。核心能力：设计三权分立角色（DBA」
- 「帮我做达梦三权分立权限设计技能。核心能力：设计三权分立角色（DBA，实例地址 host:port」
- 「db-dm-permission-design：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-permission-design",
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
不直接修改用户账户生命周期、不授予SYSDBA等高危权限、变更可回滚。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
