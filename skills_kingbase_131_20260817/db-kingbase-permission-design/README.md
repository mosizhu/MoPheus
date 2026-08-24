# db-kingbase-permission-design

## 能力简介

Kingbase权限体系设计技能。核心能力：设计角色层级结构（CREATE ROLE/GRANT/REVOKE），包括只读角色、读写角色、DDL角色、管理角色，支持Schema级权限、列级权限、存储过程权限设计，最小权限原则落地。

## 适用场景

- 新业务上线权限规划
- 最小权限整改
- 角色矩阵设计
- 列级精细化授权（PII字段保护）
- 存储过程权限分配
- 权限审计后整改

## 触发话术

- "帮我处理一下与 permission-design 相关的问题"
- "分析/输出 permission-design 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-permission-design",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不直接修改用户账号生命周期（创建/删除/锁定由账号管理技能负责）
- 不授予 SUPERUSER/BYPASSRLS/CREATEROLE/REPLICATION 等高危属性
- 不修改 sys_hba.conf 认证配置
- 不修改行级安全策略（RLS）定义
- 不修改已有角色的密码
- 变更仅限角色与角色授权，必须可回滚

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
