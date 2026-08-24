# MySQL 权限体系设计 说明文档

## 能力简介
本技能按业务角色需求设计最小权限角色矩阵，产出 CREATE ROLE/GRANT 设计稿，支持列级权限与存储过程权限设计，并可选择低风险执行（创建角色并授权），全部可回滚。用户账户生命周期由 db-mysql-account-manage 负责。

## 适用场景
- 新业务上线权限规划
- 最小权限整改、角色矩阵设计
- 列级 / 存储过程精细化授权

## 触发话术
- "设计一个app只读角色"
- "给报表账号做列级权限"
- "规划新业务的权限矩阵"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 MySQL 实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL 实例端口 |
| role_need | string | 是 | | 角色需求描述，如 app_readonly / app_rw / ops_backup / 自定义（含目标库表） |

## 输出示例
```
### 权限设计稿
- 角色 app_readonly: GRANT SELECT ON app_db.* TO 'app_readonly';
- 角色 report: GRANT SELECT(id,name,status) ON app_db.orders TO 'report';
### 可选执行（可回滚）
CREATE ROLE 'app_readonly'; GRANT SELECT ON app_db.* TO 'app_readonly';
-- 回滚: DROP ROLE 'app_readonly';
```

## 安全边界
- 本技能安全等级为 modify，变更仅限角色与 GRANT。
- 不授予 SUPER/FILE/GRANT OPTION 等高危权限；全部可回滚。
- 所有操作可追溯、可审计。

## 禁用场景
- 不操作用户账户生命周期（创建/删除/重置密码/锁定）。
- 不授予高危权限。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：新建。权限体系设计单一职责技能，safe_level=modify，tags=db-security。
