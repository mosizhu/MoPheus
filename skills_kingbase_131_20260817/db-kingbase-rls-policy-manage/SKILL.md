---
name: db-kingbase-rls-policy-manage
description: "管理 Kingbase 行级安全（RLS）策略，支持创建/启停/删除/查看数据行级访问控制。适用场景：按部门/租户/角色隔离敏感数据行的合规访问控制、最小权限落库。禁用场景：不执行建表/改列等 DDL、不调整三权分立开关、不绕过 SYSSSO 直接篡改策略。"
version: v1.0.0
tags:
  - "db-modify"
  - "db-security"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
  - name: schema_name
    type: string
    description: "目标模式名"
    required: false
  - name: table_name
    type: string
    description: "目标表名"
    required: false
  - name: policy_name
    type: string
    description: "RLS 策略名"
    required: false
support_db: kingbase
safe_level: modify
author: "出厂预置"
update_time: 2026-08-17
---

# 核心能力
对 KingbaseES 行级安全（Row Level Security, RLS）策略进行轻量、可回滚的增删改查管理，将最小权限原则直接落到数据行层面，满足等保 2.0"访问控制"与金融/政务"按角色/租户隔离数据"的合规要求。

# 操作步骤
## 1. 现状核查（先查后改）
```sql
-- 查看已启用 RLS 的表
SELECT n.nspname AS schema, c.relname AS table,
       c.relrowsecurity AS rls_enabled, c.relforcerowsecurity AS rls_forced
FROM sys_class c JOIN sys_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'r' AND c.relrowsecurity;

-- 查看已有策略定义
SELECT schemaname, tablename, policyname, roles, cmd, qual, with_check
FROM sys_policies ORDER BY schemaname, tablename;
```
> 变更前务必先 dump 上述策略定义作为回滚备份。

## 2. 启用行级安全
```sql
ALTER TABLE {schema}.{table} ENABLE ROW LEVEL SECURITY;
-- 强制对表 Owner/SYSDBA 也生效（避免 Owner 绕过）
ALTER TABLE {schema}.{table} FORCE ROW LEVEL SECURITY;
```

## 3. 创建策略
```sql
-- 仅允许本部门用户查看本行（示例：按 dept 列隔离）
CREATE POLICY p_dept_isolation ON {schema}.{table}
  FOR SELECT
  TO app_role
  USING (dept = current_setting('myapp.dept')::text);

-- 带写入校验（INSERT/UPDATE 不允许越界）
CREATE POLICY p_dept_write ON {schema}.{table}
  FOR ALL
  TO app_role
  USING (dept = current_user_dept())
  WITH CHECK (dept = current_user_dept());
```

## 4. 删除/停用
```sql
DROP POLICY {policy_name} ON {schema}.{table};
ALTER TABLE {schema}.{table} DISABLE ROW LEVEL SECURITY;
```

# 三权分立与权限要点
- **三权分立开启时**：RLS 策略统一由 **安全管理员（SYSSSO）** 创建与维护；SYSDBA、普通用户（含表 Owner）无法直接 `CREATE POLICY`，否则报权限不足。
- **三权分立未开启时**：表 Owner 或超级用户可自建策略。
- 策略角色视图：`sys_polroles`（记录策略绑定角色）、`sys_policies`（策略表达式）。
- 操作前以 SYSSSO 身份登录：`ksql -U SYSSSO -d {db_name}`。

# 与 Oracle / PostgreSQL 差异
- **vs PostgreSQL**：语法基本一致（CREATE POLICY / ENABLE ROW LEVEL SECURITY），但 Kingbase 在**三权分立**下将策略管理收口到 SYSSSO，并新增 `sys_policies`/`sys_polroles` 系统视图；PG 无三权分立概念，策略由表 Owner 或超级用户管理。
- **vs Oracle**：Oracle 等价能力是 **VPD（Virtual Private Database）**，通过 `DBMS_RLS.ADD_POLICY` 包创建策略函数，而非 SQL 级 `CREATE POLICY`；Oracle 无三权分立模型，VPD 由具备 EXECUTE 权限的用户管理。

# 安全边界与回滚
- 本技能只管理 RLS 策略，**不**执行建表/改列 DDL，不调整 `passwordcheck`、三权分立开关。
- 回滚方式：变更前用 `SELECT * FROM sys_policies` 导出原策略文本；出错时 `DROP POLICY` 后按备份重建，或 `DISABLE ROW LEVEL SECURITY` 临时放行。
- `FORCE ROW LEVEL SECURITY` 会影响表 Owner 自身查询，生产变更须在低峰执行并先验证业务账号行为。
