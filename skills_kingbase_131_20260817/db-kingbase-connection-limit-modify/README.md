# db-kingbase-connection-limit-modify 使用说明

## 能力简介
调整角色级连接数上限（ALTER ROLE ... CONNECTION LIMIT n），用于限流与多租户配额，自动记录原值并生成回滚语句。不触碰全局 max_connections 与 sys_hba.conf。

## 适用场景
- 单账号连接数限制，防止连接风暴
- 多租户连接配额管理
- 临时收紧异常账号连接上限

## 触发话术
- “把 u_app 的连接数限制到 50”
- “给这个租户账号设个连接上限”
- “限制下这个账号的连接数防止打满”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| username | string | 是 | 无 | 目标角色名 |
| connection_limit | integer | 是 | -1 | 连接数上限（-1 表示不限制） |

## 输出示例
```json
{
  "skill": "db-kingbase-connection-limit-modify",
  "username": "u_app",
  "old_limit": -1,
  "new_limit": 50,
  "rollback": "ALTER ROLE u_app CONNECTION LIMIT -1;",
  "safe": true
}
```

## 安全边界
- 不修改全局 max_connections（需重启，不在本技能范围）。
- 不修改 sys_hba.conf、不调整认证规则。
- 不终止已有连接（仅限制后续新连接）。
- 变更留痕，回滚语句随结果返回。

## 禁用场景
- 不修改全局 max_connections（需重启）
- 不修改 sys_hba.conf 或认证规则
- 不终止已有连接
- 不修改其他角色属性（密码/权限等）

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
