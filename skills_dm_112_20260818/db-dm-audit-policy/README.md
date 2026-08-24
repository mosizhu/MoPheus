# db-dm-audit-policy

## 能力简介
达梦 DM8 审计策略配置与核查技能（轻量可回滚变更）。核心能力：通过 SP_AUDIT_STMT / SP_AUDIT_OBJECT 配置语句级 / 对象级审计策略，通过 SP_SET_ENABLE_AUDIT 开启审计总开关，并基于 DBA_STMT_AUDIT_OPTS / DBA_OBJ_AUDIT_OPTS / SYSAUDITOR.V$AUDITRECORDS 核查审计覆盖与记录落盘。适用场景：等保2.0三级安全审计配置、关键操作审计覆盖、敏感表精细化监控、合规审计预检。禁用场景：不审计 SYS / SYSDBA / SYSSSO / SYSAUDITOR 系统账号；不删除数据、不修改表结构、不赋予高权限；不影响三员系统账号。

## 适用场景
等保2.0 三级「安全审计」条款配置与预检；关键操作（DDL / DCL / 登录）审计覆盖；敏感核心表精细化监控；合规审计预检。

## 触发话术
- 「请对达梦实例开启审计并配置语句级 / 对象级审计策略，实例地址 host:port」
- 「帮我做达梦审计策略配置与核查，覆盖关键操作与敏感表，且可回滚」
- 「db-dm-audit-policy：达梦审计开关与 SP_AUDIT_* 策略配置（不审计系统账号）」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-audit-policy",
  "instance": "192.168.10.10:5236",
  "enable_audit": 1,
  "stmt_audit": ["DELETE TABLE:APP_USER:ALL", "LOGIN:ALL:FAIL"],
  "obj_audit": ["SELECT:BIZ.CUSTOMER:SUCCESSFUL"],
  "records_last_24h": 123,
  "rollback": "SP_NOAUDIT_STMT(...) / SP_SET_ENABLE_AUDIT(0)",
  "status": "success"
}
```

## 安全边界
仅轻量开启审计开关与语句 / 对象级审计策略，所有操作可 SP_NOAUDIT_* / SP_SET_ENABLE_AUDIT(0) 回滚；不涉及数据删除、表结构变更、账号变更或高权限赋予；审计对象不含系统账号，不影响 SYS / SYSSSO / SYSAUDITOR。

## 禁用场景
不审计 SYS / SYSDBA / SYSSSO / SYSAUDITOR 系统账号；不删除数据、不修改表结构、不赋予高权限；不影响三员系统账号。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify，safe_level: modify）
