---
name: "db-mysql-role-management"
description: "MySQL角色生命周期管理（可控轻量变更）技能。单一职责：CREATE ROLE、对角色GRANT/REVOKE、GRANT角色TO用户、SET DEFAULT ROLE、激活角色、DROP ROLE，全部可逆可回滚。适用场景：角色体系搭建与维护、角色权限调整、角色分配给用户、默认角色设置。禁用场景：严格不沾任何索引操作（不创建/删除/修改索引，索引相关由专用技能负责）；不授予SUPER/FILE/GRANT OPTION等高危权限；不操作用户账户密码与锁定；变更仅限角色与角色授权，必须可回滚；不调用其他Skill。"
version: "v1.0.0"
tags: db-security
params:
  - name: instance_host
    type: string
    required: true
    default: ""
    desc: 目标 MySQL 实例地址（host:port）
  - name: instance_port
    type: integer
    required: false
    default: 3306
    desc: MySQL 实例端口
  - name: role_op
    type: string
    required: true
    default: ""
    desc: 角色操作：create_role / grant_to_role / revoke_from_role / grant_role_to_user / set_default_role / activate / drop_role
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 角色生命周期管理

> 单一职责：角色的创建、授权、分配、默认设置、激活与删除，全部可逆可回滚。轻量化、自包含、不依赖其他 Skill。严格不沾任何索引操作。

## 核心能力
- CREATE ROLE、对角色 GRANT/REVOKE、GRANT 角色 TO 用户、SET DEFAULT ROLE、激活角色、DROP ROLE；每项操作可回滚。

## 适用场景
- 角色体系搭建与维护、角色权限调整、角色分配给用户、默认角色设置。

## 禁用场景 / 安全边界
- 严格不沾任何索引操作（索引创建/删除/修改由专用技能负责）。
- 不授予 SUPER/FILE/GRANT OPTION 等高危权限；不操作用户账户密码与锁定。
- 本技能为角色生命周期（CREATE/ALTER/DROP ROLE、GRANT/REVOKE 角色、GRANT 角色 TO 用户、SET DEFAULT ROLE、激活角色）的唯一 owner；权限矩阵设计由 db-mysql-permission-design 负责，本技能不越界设计权限矩阵。
- 变更仅限角色与角色授权，必须可回滚；不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化步骤）
1. 解析 role_op 与目标角色/用户。
2. 执行变更前检查清单，记录回滚所需信息。
3. 执行低风险操作，验证后输出回滚命令。

## 变更前安全检查清单
- [ ] 确认角色名不与现有角色/用户冲突。
- [ ] 确认授权范围满足最小必要，不含 SUPER/FILE/GRANT OPTION。
- [ ] 记录变更前角色权限与分配，用于回滚。

## 创建角色（可逆：DROP ROLE）
```sql
CREATE ROLE 'app_rw';
-- 回滚
DROP ROLE 'app_rw';
```

## 对角色授权 / 回收（可逆）
```sql
GRANT SELECT, INSERT, UPDATE, DELETE ON app_db.* TO 'app_rw';
-- 回滚
REVOKE INSERT, UPDATE, DELETE ON app_db.* FROM 'app_rw';
```

## 将角色授予用户（可逆）
```sql
GRANT 'app_rw' TO 'app_user'@'10.0.0.%';
-- 回滚
REVOKE 'app_rw' FROM 'app_user'@'10.0.0.%';
```

## 设置默认角色（可逆）
```sql
SET DEFAULT ROLE 'app_rw' TO 'app_user'@'10.0.0.%';
-- 回滚
SET DEFAULT ROLE NONE TO 'app_user'@'10.0.0.%';
```

## 激活角色 / 删除角色（可逆）
```sql
-- 会话内激活
SET ROLE 'app_rw';
-- 删除角色
DROP ROLE 'app_rw';
-- 回滚：重新 CREATE ROLE 并恢复授权与分配
```

## 异常处理
- 操作失败捕获异常，提示检查权限与命名冲突，不向上抛出原始堆栈；失败回滚到变更前状态。

## 输出格式
- 结构化输出：操作类型 + 执行结果 + 验证 + 回滚命令。
