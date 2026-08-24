---


name: "db-dm-sqli-guard"
description: "达梦SQL注入防护检查与建议技能（纯只读）。检查数据库侧加剧SQL注入危害的配置与权限风险，结合应用层提示给出防护建议。适用场景：SQL注入风险评估、应用上线前安全评审、权限过大整改。禁用场景：不修改应用代码、不执行写操作，仅检查与产出建议。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 SQL注入防护检查

检查达梦数据库侧加剧SQL注入危害的权限过大账户、危险函数权限、UDF/存储过程风险，产出防护建议。

## 核心能力
- 检查拥有DBA/SYSDBA等高危权限的账户
- 检查危险系统函数执行权限
- 检查PUBLIC角色过度授权
- 检查存储过程/UDF执行权限
- 产出参数化查询与最小权限整改建议

## 适用场景
- SQL注入风险评估
- 应用上线前安全评审
- 权限过大整改
- 合规安全加固

## 禁用场景
- 不修改应用代码
- 不执行任何写操作
- 不修改权限配置
- 仅检查与产出建议

## 识别/检查规则
1. 高危权限账户：DBA_SYS_PRIVS中拥有SYSDBA/CREATE ANY TABLE/DROP ANY TABLE的账户
2. 危险函数权限：DBMS_LOB/UTL_FILE等包的EXECUTE权限授予PUBLIC
3. PUBLIC角色过度授权：PUBLIC拥有的危险权限
4. 存储过程风险：拥有EXECUTE ANY PROCEDURE的账户
5. 动态SQL风险：存储过程中使用DBMS_SQL/EXECUTE IMMEDIATE

## 操作模板

```sql
-- ========== 1. 检查高危权限账户 ==========
SELECT GRANTEE, PRIVILEGE, ADMIN_OPTION
  FROM DBA_SYS_PRIVS
 WHERE GRANTEE NOT IN ('SYS','SYSTEM','SYSDBA','PUBLIC')
   AND PRIVILEGE IN ('SYSDBA','SYSOPER',
     'CREATE ANY TABLE','DROP ANY TABLE',
     'CREATE ANY PROCEDURE','DROP ANY PROCEDURE',
     'EXECUTE ANY PROCEDURE','ALTER ANY TABLE',
     'GRANT ANY PRIVILEGE','GRANT ANY ROLE')
 ORDER BY GRANTEE;

-- ========== 2. 检查PUBLIC角色危险权限 ==========
SELECT PRIVILEGE, TABLE_NAME, COLUMN_NAME
  FROM DBA_TAB_PRIVS
 WHERE GRANTEE = 'PUBLIC'
   AND PRIVILEGE IN ('EXECUTE','DELETE','UPDATE','INSERT')
 ORDER BY TABLE_NAME;

-- ========== 3. 检查危险系统包执行权限 ==========
SELECT GRANTEE, OWNER, TABLE_NAME AS PACKAGE_NAME, PRIVILEGE
  FROM DBA_TAB_PRIVS
 WHERE TABLE_NAME IN ('DBMS_SQL','UTL_FILE','DBMS_LOB',
    'UTL_HTTP','UTL_TCP','UTL_SMTP','DBMS_JAVA')
   AND PRIVILEGE = 'EXECUTE'
 ORDER BY GRANTEE, TABLE_NAME;

-- ========== 4. 检查存储过程动态SQL风险 ==========
SELECT OWNER, NAME AS PROCEDURE_NAME, TYPE
  FROM DBA_SOURCE
 WHERE UPPER(TEXT) LIKE '%EXECUTE IMMEDIATE%'
    OR UPPER(TEXT) LIKE '%DBMS_SQL%'
    OR UPPER(TEXT) LIKE '%DBMS_DDL%'
 ORDER BY OWNER, NAME;

-- ========== 5. 检查应用账号权限范围 ==========
SELECT GRANTEE, PRIVILEGE, TABLE_NAME
  FROM DBA_TAB_PRIVS
 WHERE GRANTEE NOT IN ('SYS','SYSTEM','SYSDBA','PUBLIC')
   AND PRIVILEGE IN ('SELECT','INSERT','UPDATE','DELETE')
 ORDER BY GRANTEE, TABLE_NAME;
```

## 输出格式
- 高危权限清单：GRANTEE、PRIVILEGE、风险等级
- PUBLIC角色风险：PRIVILEGE、TABLE_NAME
- 动态SQL风险：OWNER、PROCEDURE_NAME
- 整改建议：REVOKE语句模板、参数化查询建议

## 异常处理
- DBA_SOURCE查询慢 -> 限制OWNER范围分批查询
- 应用账号权限过大 -> 建议REVOKE多余权限，仅保留业务所需
- PUBLIC角色有UTL_FILE权限 -> 建议REVOKE EXECUTE ON UTL_FILE FROM PUBLIC
