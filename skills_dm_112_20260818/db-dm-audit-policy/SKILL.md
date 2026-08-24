---
name: "db-dm-audit-policy"
description: "达梦 DM8 审计策略配置与核查技能（轻量可回滚变更）。核心能力：通过 SP_AUDIT_STMT / SP_AUDIT_OBJECT 配置语句级 / 对象级审计策略，通过 SP_SET_ENABLE_AUDIT 开启审计总开关，并基于 DBA_STMT_AUDIT_OPTS / DBA_OBJ_AUDIT_OPTS / SYSAUDITOR.V$AUDITRECORDS 核查审计覆盖与记录落盘。适用场景：等保2.0三级安全审计配置、关键操作审计覆盖、敏感表精细化监控、合规审计预检。禁用场景：不审计 SYS / SYSDBA / SYSSSO / SYSAUDITOR 系统账号；不删除数据、不修改表结构、不赋予高权限；不影响三员系统账号。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host" type: "string" required: true default: "" desc: "达梦实例地址（host:port）"
  - name: "instance_port" type: "integer" required: false default: 5236 desc: "达梦实例端口"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 审计策略配置与核查

> 轻量可回滚变更（safe_level: modify）。开启审计开关、配置语句级 / 对象级审计策略，并核查审计覆盖与记录落盘。所有操作可 SP_NOAUDIT_* / SP_SET_ENABLE_AUDIT(0) 回滚。自包含。

## 核心能力
- 开启 / 核查审计总开关（SP_SET_ENABLE_AUDIT / ENABLE_AUDIT）
- 配置语句级审计（SP_AUDIT_STMT）与对象级审计（SP_AUDIT_OBJECT）
- 核查审计策略设置（DBA_STMT_AUDIT_OPTS / DBA_OBJ_AUDIT_OPTS / SYSAUDITOR.SYSAUDIT）
- 核查审计记录落盘（SYSAUDITOR.V$AUDITRECORDS）

## 适用场景
- 等保2.0 三级「安全审计」条款配置与预检
- 关键操作（DDL / DCL / 登录）审计覆盖
- 敏感核心表精细化监控

## 禁用场景
- 不审计 SYS / SYSDBA / SYSSSO / SYSAUDITOR 系统账号（审计对象仅限业务账号与业务对象）
- 不删除数据、不修改表结构、不赋予高权限
- 不影响三员系统账号

## 变更前检查清单
- [ ] 以审计管理员 SYSAUDITOR 登录（安全版为 SYSSSO），具备 AUDIT DATABASE 权限
- [ ] 记录原 ENABLE_AUDIT 值：`SELECT SF_GET_PARA_VALUE(1,'ENABLE_AUDIT');`
- [ ] 确认审计磁盘空间充足：`SELECT PARA_NAME,PARA_VALUE FROM V$DM_INI WHERE PARA_NAME IN ('AUDIT_SPACE_LIMIT','AUD_PATH');`
- [ ] 明确审计范围，避免全量审计拖累性能
- [ ] 严禁对系统账号（SYS / SYSDBA / SYSSSO / SYSAUDITOR）设置审计

## 操作模板

```sql
-- 前置：必须以审计管理员 SYSAUDITOR 登录
-- CONN SYSAUDITOR/<pwd>

-- ========== 1. 核查当前审计开关（0=关闭 1=普通审计 2=普通+实时审计） ==========
SELECT PARA_NAME, PARA_VALUE FROM V$DM_INI WHERE PARA_NAME = 'ENABLE_AUDIT';

-- ========== 2. 开启普通审计（即时生效，需 SYSAUDITOR） ==========
SP_SET_ENABLE_AUDIT(1);
-- 等价写法（DM8）：SP_SET_PARA_VALUE(1,'ENABLE_AUDIT',1);

-- ========== 3. 语句级审计（USERNAME=NULL 表示全体用户；此处仅审计业务账号） ==========
SP_AUDIT_STMT('DELETE TABLE', 'APP_USER', 'ALL');
SP_AUDIT_STMT('UPDATE TABLE', 'APP_USER', 'ALL');
SP_AUDIT_STMT('USER',         'APP_USER', 'SUCCESSFUL');
SP_AUDIT_STMT('LOGIN',        NULL,      'FAIL');   -- 全体用户登录失败

-- ========== 4. 对象级审计（敏感核心表，按 模式.表 指定） ==========
SP_AUDIT_OBJECT('SELECT', 'APP_USER', 'BIZ', 'CUSTOMER', 'SUCCESSFUL');
SP_AUDIT_OBJECT('UPDATE', 'APP_USER', 'BIZ', 'CUSTOMER', 'ALL');

-- ========== 5. 核查审计策略设置 ==========
SELECT * FROM DBA_STMT_AUDIT_OPTS;
SELECT * FROM DBA_OBJ_AUDIT_OPTS;
SELECT TYPE, USERID, LEVEL$, WHENEVER FROM SYSAUDITOR.SYSAUDIT;

-- ========== 6. 核查审计记录落盘 ==========
SELECT USERNAME, OPCODE, OBJNAME, OPTIME
  FROM SYSAUDITOR.V$AUDITRECORDS
 WHERE SYSDATE - OPTIME < 1
 ORDER BY OPTIME DESC;
```

## 回滚方案
```sql
-- 取消语句级审计（取消参数须与开启参数 TYPE / USERNAME / WHENEVER 完全匹配）
SP_NOAUDIT_STMT('DELETE TABLE', 'APP_USER', 'ALL');
SP_NOAUDIT_STMT('UPDATE TABLE', 'APP_USER', 'ALL');
SP_NOAUDIT_STMT('USER',         'APP_USER', 'SUCCESSFUL');
SP_NOAUDIT_STMT('LOGIN',        NULL,      'FAIL');
-- 取消对象级审计
SP_NOAUDIT_OBJECT('SELECT', 'APP_USER', 'BIZ', 'CUSTOMER', 'SUCCESSFUL');
SP_NOAUDIT_OBJECT('UPDATE', 'APP_USER', 'BIZ', 'CUSTOMER', 'ALL');
-- 回滚审计总开关（如本次为首次开启）
SP_SET_ENABLE_AUDIT(0);
```

## 安全边界
仅轻量开启审计开关与语句 / 对象级审计策略，所有操作可 SP_NOAUDIT_* / SP_SET_ENABLE_AUDIT(0) 回滚；不涉及数据删除、表结构变更、账号变更或高权限赋予；审计对象不含系统账号，不影响 SYS / SYSSSO / SYSAUDITOR。

## 异常处理
- -6118 无 AUDIT DATABASE 权限：确认以 SYSAUDITOR（安全版 SYSSSO）登录
- 取消审计不生效：取消参数须与开启参数完全匹配（TYPE / USERNAME / WHENEVER 一致）
- 审计文件写满：检查 AUDIT_SPACE_LIMIT 与 AUDIT_FILE_FULL_MODE，及时备份清理

## 输出格式
```json
{
  "skill": "db-dm-audit-policy",
  "instance": "<instance_host>:<instance_port>",
  "enable_audit": 1,
  "stmt_audit": ["DELETE TABLE:APP_USER:ALL", "LOGIN:ALL:FAIL"],
  "obj_audit": ["SELECT:BIZ.CUSTOMER:SUCCESSFUL"],
  "records_last_24h": 123,
  "rollback": "SP_NOAUDIT_STMT(...) / SP_SET_ENABLE_AUDIT(0)",
  "status": "success"
}
```
