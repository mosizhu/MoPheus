---
name: db-kingbase-audit-policy-manage
description: "管理 Kingbase 内置 sys_audit 审计策略（语句/对象/用户/登录审计），支持配置与清理。适用场景：等保 2.0 三级"安全审计"落地、关键表与高危操作留痕、独立审计管理员运维。禁用场景：不读取/导出审计记录本身（仅配置策略）、不关闭 sys_audit 扩展、不调整三权分立开关。"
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
  - name: audit_scope
    type: string
    description: "审计维度：stmt/object/user/login"
    required: false
  - name: audit_target
    type: string
    description: "被审计对象（语句类型/模式/表/用户名）"
    required: false
  - name: while_flag
    type: string
    description: "触发条件：success/failure/all，默认 all"
    required: false
support_db: kingbase
safe_level: modify
author: "出厂预置"
update_time: 2026-08-17
---

# 核心能力
对 KingbaseES 内置 `sys_audit` 审计扩展进行轻量、可回滚的策略配置与清理，覆盖语句级、对象级、用户级、登录级四类审计，满足等保 2.0 三级"安全审计"条款，并确保审计由独立**审计管理员（SYSAUDIT）**管控。

# 操作步骤
## 1. 前置核查
```sql
-- 确认扩展已加载
SELECT * FROM sys_extension WHERE extname = 'sys_audit';
-- 未加载则由 SYSAUDIT 创建
CREATE EXTENSION IF NOT EXISTS sys_audit;

-- 查看当前已配置审计（变更前必查，作为回滚备份）
SELECT * FROM sys_audit_stmt;
SELECT * FROM sys_audit_object;
SELECT * FROM sys_audit_user;
```

## 2. 配置审计策略
```sql
-- 语句级：对 public 模式所有 DDL 成功操作审计
SELECT set_audit_stmt('STMT_DDL', 'public', 'success');
-- 对象级：对 public.t_account 表的 SELECT/UPDATE 审计
SELECT set_audit_object('TABLE', 'public', 't_account', 'all');
-- 用户级：对用户 user01 的所有操作审计
SELECT set_audit_user('USER', 'user01', 'all');
-- 登录级：对所有用户登录成功/失败审计
SELECT set_audit_user('LOGIN', 'null', 'all');
```

## 3. 清理审计策略（回滚/收敛）
```sql
SELECT clear_audit_stmt('STMT_DDL', 'public');
SELECT clear_audit_object('TABLE', 'public', 't_account');
SELECT clear_audit_user('USER', 'user01');
```

## 4. 验证与查看记录（仅 SYSAUDIT）
```sql
-- 审计记录视图（普通用户/SYSDBA 不可见）
SELECT * FROM sys_audit_records ORDER BY audit_time DESC LIMIT 100;
```

# 三权分立与权限要点
- 审计策略**只能由 SYSAUDIT（审计管理员）**配置；SYSSSO 不能关闭/清空审计；SYSDBA 不能查看 `sys_audit_records`。
- 以 SYSAUDIT 身份登录：`ksql -U SYSAUDIT -d {db_name}`。
- 审计记录独立存储，日志增长需配合归档策略（见安全边界）。

# 与 Oracle / PostgreSQL 差异
- **vs PostgreSQL**：PG 社区依赖 `pgaudit` 第三方扩展或 log 审计；Kingbase 内置 `sys_audit` 扩展并配合三权分立实现审计管理员独立管控，原生视图 `sys_audit_records` 直接供 SYSAUDIT 查询。
- **vs Oracle**：Oracle 用 `AUDIT`/`NOAUDIT` 或 Unified Audit（`DBMS_AUDIT_MGMT`）管理，审计视图为 `DBA_AUDIT_TRAIL`/`UNIFIED_AUDIT_TRAIL`；Kingbase 以函数 `set_audit_*` 配置、独立管理员隔离，模型更贴合等保三权分立。

# 安全边界与回滚
- 本技能只配置审计策略，**不**读取/导出审计记录、不卸载 `sys_audit`、不调整三权分立。
- 回滚方式：变更前用 `SELECT * FROM sys_audit_stmt/sys_audit_object/sys_audit_user` 导出当前策略；收敛或出错时以 `clear_audit_*` 对应函数撤销，再按需 `set_audit_*` 还原。
- 审计日志持续累积，需规划 `sys_audit` 日志表归档/清理与留存周期（等保要求审计记录至少留存 6 个月）。
