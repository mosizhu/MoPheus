# db-kingbase-audit-policy-manage
## 能力简介
轻量管理 KingbaseES 内置 sys_audit 审计扩展的策略，覆盖语句级、对象级、用户级、登录级四类审计的配置与清理。等保 2.0 三级"安全审计"落地手段，审计策略由独立审计管理员（SYSAUDIT）管控。

## 适用场景
- 等保三级要求高危操作（DDL、特权账号）全面留痕。
- 对核心表（账户、订单）的读改写审计。
- 关键账号行为审计与异常回溯。
- 审计策略收敛/临时开启专项审计。

## 触发话术
- "给 public 模式所有 DDL 加审计"
- "对用户 user01 的所有操作审计"
- "开启登录审计"
- "撤掉 t_account 表的对象审计"
- "现在配置了哪些审计策略"

## 入参说明
- instance_host（可选）：目标实例主机。
- db_name（可选）：目标数据库名。
- port（可选）：端口，默认 54321。
- audit_scope（可选）：审计维度 stmt/object/user/login。
- audit_target（可选）：被审计对象（语句类型/模式/表/用户名）。
- while_flag（可选）：触发条件 success/failure/all，默认 all。

## 输出示例
```
已配置语句审计：sys_audit_stmt  => STMT_DDL / public / success
已配置对象审计：sys_audit_object => TABLE / public / t_account / all
已配置登录审计：sys_audit_user   => LOGIN / null / all
```

## 安全边界
仅配置与清理审计策略；不读取/导出审计记录、不卸载 sys_audit 扩展、不调整三权分立；记录查看须以 SYSAUDIT 登录。

## 禁用场景
- 不关闭审计、不篡改 sys_audit_records、不修改非审计类安全参数。
- 回滚方式：变更前导出 sys_audit_stmt/sys_audit_object/sys_audit_user 现状，出错时 clear_audit_* 撤销并按备份 set_audit_* 还原。

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
