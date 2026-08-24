# db-dm-user-password-reset

## 能力简介
达梦普通账号密码合规重置技能（可控轻量变更）。核心能力：ALTER USER IDENTIFIED BY合规重置密码，校验密码复杂度与过期策略。适用场景：普通账号密码过期重置、密码遗忘重置。禁用场景：不重置SYS等系统账号、不修改账号权限、不锁定或解锁账号。

## 适用场景
普通账号密码过期重置、密码遗忘重置。

## 触发话术
- 「请对达梦实例执行达梦普通账号密码合规重置技能（可控轻量变更）。核心能力：AL」
- 「帮我做达梦普通账号密码合规重置技能（可控轻量变更）。核心能力：AL，实例地址 host:port」
- 「db-dm-user-password-reset：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-user-password-reset",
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
不重置SYS等系统账号、不修改账号权限、不锁定或解锁账号。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
