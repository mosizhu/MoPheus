# db-dm-role-management

## 能力简介
达梦角色生命周期管理技能（可控轻量变更）。核心能力：CREATE ROLE、GRANT/REVOKE角色权限、角色分配给用户、SET DEFAULT ROLE、激活角色、DROP ROLE，全部可逆可回滚。适用场景：角色体系搭建与维护、角色权限调整、角色分配管理。禁用场景：不授予SYSDBA等高危权限；变更仅限角色与角色授权，必须可回滚。

## 适用场景
角色体系搭建与维护、角色权限调整、角色分配管理。

## 触发话术
- 「请对达梦实例执行达梦角色生命周期管理技能（可控轻量变更）。核心能力：CREA」
- 「帮我做达梦角色生命周期管理技能（可控轻量变更）。核心能力：CREA，实例地址 host:port」
- 「db-dm-role-management：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-role-management",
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
不授予SYSDBA等高危权限；变更仅限角色与角色授权，必须可回滚。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
