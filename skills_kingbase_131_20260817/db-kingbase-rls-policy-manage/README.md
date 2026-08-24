# db-kingbase-rls-policy-manage
## 能力简介
轻量管理 KingbaseES 行级安全（RLS）策略，覆盖启用/停用表级 RLS、创建/删除/查看策略，将最小权限原则落到数据行，满足等保"访问控制"与租户/部门数据隔离要求。三权分立开启后由安全管理员（SYSSSO）统一管理。

## 适用场景
- 多租户 SaaS 按租户 ID 隔离行数据。
- 政务/金融按部门、岗位隔离敏感记录。
- 等保 2.0 三级"访问控制"条款落地。
- 临时对运维账号开放受限行视图。

## 触发话术
- "给用户 app_role 在订单表上加行级隔离"
- "把客户表开启行级安全，按部门过滤"
- "查看现在有哪些 RLS 策略"
- "撤掉某张表的 RLS 策略"

## 入参说明
- instance_host（可选）：目标实例主机。
- db_name（可选）：目标数据库名。
- port（可选）：端口，默认 54321。
- schema_name（可选）：模式名。
- table_name（可选）：表名。
- policy_name（可选）：策略名。

## 输出示例
```
schema  | table  | policyname        | roles     | cmd  | qual
--------+--------+-------------------+-----------+------+---------------------------
public  | orders | p_tenant_isol     | {app_role}| ALL  | tenant_id = current_tenant()
已启用 RLS 且 FORCE：public.orders = true/true
```

## 安全边界
仅管理 RLS 策略与表级 RLS 开关；不执行建表/改列 DDL；三权分立下必须以 SYSSSO 身份操作。

## 禁用场景
- 不调整三权分立总开关、不修改密码/审计策略、不执行 DDL 结构变更。
- 回滚方式：变更前导出 `sys_policies` 原策略文本，`DROP POLICY` 后按备份重建，或 `DISABLE ROW LEVEL SECURITY` 临时放行。

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
