# db-kingbase-user-disable-switch 使用说明

## 能力简介
对普通账号做登录态切换（NOLOGIN/LOGIN），仅禁用登录能力、不删除账号、不破坏权限。变更可回滚（反向 ALTER ROLE）。

## 适用场景
- 离职/闲置账号禁用
- 临时启用被禁用账号
- 安全加固时收紧闲置账号入口

## 触发话术
- “把这个闲置账号禁用了”
- “临时启用一下 u_idle”
- “把离职同事的账号登录关掉”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| username | string | 是 | 无 | 目标账号名 |
| action | string | 是 | disable | disable(置NOLOGIN) / enable(置LOGIN) |

## 输出示例
```json
{
  "skill": "db-kingbase-user-disable-switch",
  "username": "u_idle",
  "action": "disable",
  "result": "NOLOGIN set",
  "rollback": "ALTER ROLE u_idle LOGIN;",
  "safe": true
}
```

## 安全边界
- 不删除账号、不修改密码、不改动权限。
- 不处理超级管理员账号（须走变更工单）。
- 已建立的活跃会话不受影响，仅阻止后续新登录。
- 变更留痕，回滚语句随结果返回。

## 禁用场景
- 不删除账号
- 不修改密码或权限
- 不处理超级管理员账号
- 不终止已建立的活跃会话

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
