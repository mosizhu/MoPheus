# db-dm-user-disable-switch

## 能力简介
达梦闲置账号启用/禁用切换技能（可控轻量变更）。核心能力：对普通闲置账号执行ACCOUNT LOCK/UNLOCK切换，不删除账号，自动记录原值并生成回滚。适用场景：离职/闲置账号禁用、临时启用账号。禁用场景：不删除账号、不修改密码、不处理SYS等系统账号。

## 适用场景
离职/闲置账号禁用、临时启用账号。

## 触发话术
- 「请对达梦实例执行达梦闲置账号启用/禁用切换技能（可控轻量变更）。核心能力：对」
- 「帮我做达梦闲置账号启用/禁用切换技能（可控轻量变更）。核心能力：对，实例地址 host:port」
- 「db-dm-user-disable-switch：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-user-disable-switch",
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
不删除账号、不修改密码、不处理SYS等系统账号。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
