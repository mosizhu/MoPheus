---
name: "db-dm-three-power-separation"
description: "达梦 DM8 三权分立合规核查技能（纯只读）。核心能力：核查数据库管理员 SYSDBA、安全管理员 SYSSSO、审计管理员 SYSAUDITOR 三员账号是否独立启用与权限分离，基于 DBA_USERS / DBA_ROLE_PRIVS / DBA_SYS_PRIVS 等数据字典验证三权分立落地，并核查远程 SYSDBA 登录限制与越权高权限持有情况，输出分离合规结论与差距项。适用场景：等保2.0三级三权分立预检、安全合规核查、账号权限审计、监管检查准备。禁用场景：不修改任何配置与账号、不执行任何写操作，仅读取数据字典并产出只读核查报告；严禁对 SYS / SYSSSO / SYSAUDITOR 系统账号执行变更。"
version: "v1.0.0"
tags: db-security
params:
  - name: "instance_host" type: "string" required: true default: "" desc: "达梦实例地址（host:port）"
  - name: "instance_port" type: "integer" required: false default: 5236 desc: "达梦实例端口"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 三权分立合规核查

> 纯只读（safe_level: query）。核查 SYSDBA / SYSSSO / SYSAUDITOR 三员角色分离与权限，读取数据字典，输出分离合规结论。自包含、不依赖其他 Skill。

## 核心能力
- 核查三员账号存在性与状态（DBA_USERS）
- 核查三员角色归属与系统权限分离（DBA_ROLE_PRIVS / DBA_SYS_PRIVS）
- 核查远程 SYSDBA 登录限制（ENABLE_REMOTE_SYSDBA）
- 核查普通业务账号越权持有 SYSDBA / SYSOPER 高权限
- 输出三权分立合规结论与差距项

## 适用场景
- 等保2.0 三级「访问控制-三权分立」条款预检
- 安全合规例行核查、账号权限审计
- 监管检查 / 内部审计准备

## 禁用场景
- 不修改任何配置与账号，不执行任何写操作
- 仅读取数据字典并产出只读核查报告
- 严禁对 SYS / SYSSSO / SYSAUDITOR 系统账号执行变更

## 核查流程（全部只读查询）

```sql
-- ========== 1. 三员账号存在性与状态 ==========
SELECT USERNAME, ACCOUNT_STATUS, LOCK_DATE, EXPIRY_DATE, CREATED
  FROM DBA_USERS
 WHERE USERNAME IN ('SYSDBA','SYSSSO','SYSAUDITOR')
 ORDER BY USERNAME;

-- ========== 2. 三员角色归属（确认各司其职） ==========
SELECT GRANTEE, GRANTED_ROLE, ADMIN_OPTION, DEFAULT_ROLE
  FROM DBA_ROLE_PRIVS
 WHERE GRANTEE IN ('SYSDBA','SYSSSO','SYSAUDITOR')
 ORDER BY GRANTEE, GRANTED_ROLE;

-- ========== 3. 三员系统权限分离核查（SYSDBA 不应持有 AUDIT DATABASE 等审计/安全类高危权限） ==========
SELECT GRANTEE, PRIVILEGE, ADMIN_OPTION
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE IN ('SYSDBA','SYSSSO','SYSAUDITOR')
 ORDER BY GRANTEE, PRIVILEGE;

-- ========== 4. 远程 SYSDBA 登录限制（三权分立下应禁用，取值 0=禁用 1=允许） ==========
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'ENABLE_REMOTE_SYSDBA';

-- ========== 5. 普通业务账号越权持有 SYSDBA / SYSOPER（应为空） ==========
SELECT GRANTEE, PRIVILEGE
  FROM DBA_SYS_PRIVS
 WHERE PRIVILEGE IN ('SYSDBA','SYSOPER')
   AND GRANTEE NOT IN ('SYSDBA','SYSSSO','SYSAUDITOR','SYS');
```

## 合规判定规则
- 三员账号均存在且 ACCOUNT_STATUS='OPEN' → 基础成立
- 权限不交叉：SYSDBA 不含 AUDIT DATABASE；SYSAUDITOR 仅审计职责；SYSSSO 仅安全管理职责 → 分离合规
- ENABLE_REMOTE_SYSDBA = 0 → 满足远程收敛基线
- 第 5 步返回任意普通账号持有 SYSDBA / SYSOPER → 严重违规（越权）

## 输出格式
```json
{
  "skill": "db-dm-three-power-separation",
  "instance": "<instance_host>:<instance_port>",
  "three_power_separation": {
    "sysdba":    { "exists": true, "status": "OPEN" },
    "syssso":    { "exists": true, "status": "OPEN" },
    "sysauditor":{ "exists": true, "status": "OPEN" },
    "remote_sysdba_disabled": true
  },
  "separation_compliant": true,
  "findings": ["三权分立已启用且权限分离合规"],
  "risk_level": "低",
  "status": "success"
}
```

## 异常处理
- ORA-00942 / 视图不存在：确认以 SYSDBA 或 SYSAUDITOR 登录并具备数据字典视图权限
- 三员账号缺失（SYSSSO / SYSAUDITOR 不存在）：三权分立未启用，需重新初始化或启用安全版
- 权限交叉（SYSDBA 持 AUDIT DATABASE）：记录为差距项，建议拆分至 SYSAUDITOR
