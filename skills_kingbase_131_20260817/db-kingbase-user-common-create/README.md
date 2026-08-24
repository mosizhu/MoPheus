# db-kingbase-user-common-create 使用说明

## 能力简介
创建普通业务账号，按最小权限授予指定库/schema 的常规 DML（SELECT/INSERT/UPDATE/DELETE）权限，不含 DDL 与超级权限。变更可回滚（DROP ROLE）。

## 适用场景
- 新业务接入账号开通
- 应用服务账号创建
- 多租户普通业务账号发放

## 触发话术
- “给新业务建个应用账号”
- “开个只能读写 public 表的账号”
- “建个普通业务用户，不要 DDL 权限”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| username | string | 是 | 无 | 新建业务账号名 |
| password | string | 是 | 无 | 新账号密码（须满足密码策略） |
| target_db | string | 是 | 无 | 授权访问的数据库名 |
| schema | string | 否 | public | 授权 schema |

## 输出示例
```json
{
  "skill": "db-kingbase-user-common-create",
  "username": "u_app",
  "target_db": "appdb",
  "schema": "public",
  "privileges": "CONNECT + DML",
  "rollback": "DROP ROLE u_app;",
  "safe": true
}
```

## 安全边界
- 绝不赋予 SUPERUSER、绝不允许 DROP DATABASE 等高危操作。
- 不授予 DDL（CREATE/ALTER/DROP 对象）权限。
- 不修改、不删除已有账号；密码须满足实例密码策略。
- 变更留痕，回滚语句随结果返回。

## 禁用场景
- 不赋予 superuser 或 DROP DATABASE 等高危权限
- 不授予 DDL 权限
- 不修改或删除已有账号
- 不调整实例级安全/认证配置

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
