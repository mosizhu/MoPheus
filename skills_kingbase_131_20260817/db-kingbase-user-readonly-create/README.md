# db-kingbase-user-readonly-create 使用说明

## 能力简介
创建仅具 CONNECT 与只读（SELECT）权限的运维账号，遵循最小权限原则，默认无写权限、无超级权限、无 DDL 权限。变更可回滚（DROP ROLE）。

## 适用场景
- 监控/只读审计账号开通
- 第三方只读接入账号创建
- 临时只读查询账号发放

## 触发话术
- “建一个只能查数据的只读账号”
- “开个监控用的只读运维账号”
- “给审计系统发个只读账号”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| username | string | 是 | 无 | 新建只读账号名 |
| password | string | 是 | 无 | 新账号密码（须满足密码策略） |
| target_db | string | 是 | 无 | 授权访问的数据库名 |

## 输出示例
```json
{
  "skill": "db-kingbase-user-readonly-create",
  "username": "u_readonly",
  "target_db": "appdb",
  "privileges": "CONNECT + SELECT(只读)",
  "rollback": "DROP ROLE u_readonly;",
  "safe": true
}
```

## 安全边界
- 绝不赋予 SUPERUSER / CREATEDB / CREATEROLE。
- 绝不授予 INSERT/UPDATE/DELETE/DDL 等写权限。
- 不修改、不删除已有账号；密码须满足实例密码策略。
- 变更留痕，回滚语句随结果返回。

## 禁用场景
- 不赋予 superuser 或写/DDL 权限
- 不修改或删除已有账号
- 不修改账号密码（重置请用 user-password-reset）
- 不调整实例级安全/认证配置

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
