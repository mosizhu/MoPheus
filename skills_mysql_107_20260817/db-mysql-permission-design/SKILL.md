---
name: "db-mysql-permission-design"
description: "MySQL权限体系设计（可控轻量变更）技能。单一职责：按业务角色需求设计最小权限角色矩阵，产出CREATE ROLE/GRANT设计稿，支持列级权限与存储过程权限设计，并可选择低风险执行授权（对已有角色/用户执行 GRANT），全部可回滚。适用场景：新业务上线权限规划、最小权限整改、角色矩阵设计、列级/存储过程精细化授权。禁用场景：不直接修改用户账户本身的生命周期（创建/删除/重置密码/锁定由db-mysql-account-manage负责）；不授予SUPER/FILE/GRANT OPTION等高危权限；变更仅限角色与GRANT，必须可回滚；不调用其他Skill。"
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
  - name: role_need
    type: string
    required: true
    default: ""
    desc: 角色需求描述，如 app_readonly / app_rw / ops_backup / 自定义（含目标库表）
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 权限体系设计

> 单一职责：按业务角色需求设计最小权限角色矩阵并产出 CREATE ROLE/GRANT 设计稿，可选低风险执行。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 设计最小权限角色矩阵，产出 CREATE ROLE/GRANT 设计稿；支持列级权限与存储过程权限；可选对角色/用户执行 GRANT 授权，全部可回滚。

## 适用场景
- 新业务上线权限规划、最小权限整改、角色矩阵设计、列级/存储过程精细化授权。

## 禁用场景 / 安全边界
- 不直接操作用户账户生命周期（创建/删除/重置密码/锁定由 db-mysql-account-manage 负责）。
- 不授予 SUPER / FILE / GRANT OPTION 等高危权限。
- 角色 DDL 生命周期（CREATE/ALTER/DROP ROLE、GRANT/REVOKE 角色）由 db-mysql-role-management 为唯一 owner；本技能偏权限矩阵设计与可选授权执行，不越界创建/删除/修改角色本身。
- 变更仅限角色与 GRANT，必须可回滚；不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化步骤）
1. 解析 role_need，确定目标库表与所需操作。
2. 设计最小权限角色矩阵，输出 CREATE ROLE/GRANT 设计稿。
3. （可选执行）创建角色并授权，验证后输出回滚命令。

## 最小权限角色矩阵（设计稿模板）
| 角色 | 目标对象 | 权限 | 禁止 |
|------|---------|------|------|
| app_readonly | db.* | SELECT | 写权限 |
| app_rw | db.* | SELECT,INSERT,UPDATE,DELETE | DDL/SUPER |
| ops_backup | db.* | SELECT,RELOAD,LOCK TABLES,REPLICATION CLIENT | 写业务数据 |
| report | db.fact | SELECT(列级) | 全表/写 |

## 设计稿与可选执行（可回滚）
```sql
-- 设计稿：创建只读角色
CREATE ROLE 'app_readonly';
GRANT SELECT ON app_db.* TO 'app_readonly';
-- 列级权限（精细化）
CREATE ROLE 'report';
GRANT SELECT (id, name, status) ON app_db.orders TO 'report';
-- 存储过程权限
CREATE ROLE 'proc_run';
GRANT EXECUTE ON PROCEDURE app_db.p_calc TO 'proc_run';

-- 可选执行（低风险、可逆）：确认后创建并授权
-- CREATE ROLE 'app_readonly'; GRANT SELECT ON app_db.* TO 'app_readonly';
-- 验证
SHOW GRANTS FOR 'app_readonly';
-- 回滚
DROP ROLE 'app_readonly';          -- 角色级回滚
-- 或 REVOKE SELECT ON app_db.* FROM 'app_readonly';  -- 权限级回滚
```

## 变更前安全检查清单
- [ ] 确认角色名不与现有角色/用户冲突（SELECT FROM mysql.role_edges / mysql.user）。
- [ ] 确认权限范围满足最小必要，不含 SUPER/FILE/GRANT OPTION。
- [ ] 记录设计稿与执行前角色清单，用于回滚。

## 异常处理
- 创建/授权失败捕获异常，提示检查权限与命名冲突，不向上抛出原始堆栈；失败直接回滚已创建角色。

## 输出格式
- 结构化输出：角色矩阵 + CREATE ROLE/GRANT 设计稿 + （如执行）执行结果与回滚命令。
