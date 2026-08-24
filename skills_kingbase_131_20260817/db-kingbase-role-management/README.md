# db-kingbase-role-management

## 能力简介

Kingbase角色生命周期管理技能。CREATE ROLE、GRANT/REVOKE、GRANT角色TO用户、SET DEFAULT ROLE、DROP ROLE，全部可逆可回滚。

## 适用场景

- 角色体系搭建与维护；角色权限调整；角色分配给用户

## 触发话术

- "角色体系搭建与维护"
- "角色权限调整"
- "角色分配给用户"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-role-management",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 不授予SUPERUSER/BYPASSRLS等高危属性；不操作用户密码与锁定；变更仅限角色与角色授权，必须可回滚

## 禁用场景

- 不授予SUPERUSER/BYPASSRLS等高危属性；不操作用户密码与锁定；变更仅限角色与角色授权，必须可回滚

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
