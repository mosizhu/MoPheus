# MySQL 角色生命周期管理 说明文档

## 能力简介
本技能管理 MySQL 角色生命周期：CREATE ROLE、对角色 GRANT/REVOKE、GRANT 角色 TO 用户、SET DEFAULT ROLE、激活角色、DROP ROLE，全部可逆可回滚。严格不沾任何索引操作（索引相关由专用技能负责）。

## 适用场景
- 角色体系搭建与维护
- 角色权限调整
- 角色分配给用户、默认角色设置

## 触发话术
- "创建一个app_rw角色并授权"
- "把app_rw角色分配给app_user"
- "删除多余的角色"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 MySQL 实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL 实例端口 |
| role_op | string | 是 | | 角色操作：create_role / grant_to_role / revoke_from_role / grant_role_to_user / set_default_role / activate / drop_role |

## 输出示例
```
### 角色操作结果
- 操作: grant_role_to_user
- 目标: 角色 app_rw -> app_user@10.0.0.%
- 验证: SHOW GRANTS FOR 'app_user'@'10.0.0.%' 含 app_rw
- 回滚: REVOKE 'app_rw' FROM 'app_user'@'10.0.0.%';
```

## 安全边界
- 本技能安全等级为 modify，变更均可逆可回滚。
- 严格不沾任何索引操作；不授予 SUPER/FILE/GRANT OPTION 等高危权限。
- 所有操作可追溯、可审计。

## 禁用场景
- 不创建/删除/修改任何索引。
- 不操作用户账户密码与锁定。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：新建。角色生命周期管理单一职责技能，safe_level=modify，tags=db-security。
