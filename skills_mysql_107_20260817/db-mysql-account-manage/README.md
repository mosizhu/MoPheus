# MySQL 账号生命周期管理 说明文档

## 能力简介
本技能管理 MySQL 账号生命周期：创建账号、合规密码重置、锁定/解锁、回收（DROP USER），全部可逆可回滚。接收自权限扫描迁移的账号创建/密码重置/锁定解锁职责。

## 适用场景
- 新业务账号开通
- 密码合规轮换
- 闲置/风险账号锁定、离职账号回收

## 触发话术
- "创建一个app业务账号"
- "把old_user账号锁定"
- "回收离职员工的数据库账号"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 MySQL 实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL 实例端口 |
| account_op | string | 是 | | 账号操作：create / reset_password / lock / unlock / drop |

## 输出示例
```
### 账号操作结果
- 操作: lock
- 目标: old_user@%
- 验证: account_locked=Y
- 回滚: ALTER USER 'old_user'@'%' ACCOUNT UNLOCK;
```

## 安全边界
- 本技能安全等级为 modify，变更均可逆可回滚。
- 不授予 SUPER/FILE/GRANT OPTION 等高危权限；不修改实例级参数。
- 所有操作可追溯、可审计。

## 禁用场景
- 不授予高危权限。
- 回收（DROP USER）前未二次确认与保存 GRANTS 不执行。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：新建。账号生命周期管理单一职责技能（接收权限扫描迁移的账号创建/密码重置/锁定解锁），safe_level=modify，tags=db-security。
