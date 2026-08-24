# db-dm-user-readonly-create

## 能力简介
达梦只读运维账号快速创建技能。核心能力：CREATE USER + GRANT SELECT，无写权限、无DDL权限、无SYSDBA。包含表空间配额、Profile分配、回滚（DROP USER）。适用场景：监控系统只读账号开通、审计账号开通、第三方只读数据接入、数据分析只读账号。禁用场景：不赋予SYSDBA/SYSOPER等高危权限、不授予INSERT/UPDATE/DELETE/DDL权限。

## 适用场景
监控系统只读账号开通、审计账号开通、第三方只读数据接入、数据分析只读账号。

## 触发话术
- 「请对达梦实例执行达梦只读运维账号快速创建技能。核心能力：CREATE USE」
- 「帮我做达梦只读运维账号快速创建技能。核心能力：CREATE USE，实例地址 host:port」
- 「db-dm-user-readonly-create：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-user-readonly-create",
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
不赋予SYSDBA/SYSOPER等高危权限、不授予INSERT/UPDATE/DELETE/DDL权限。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
