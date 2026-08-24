---
name: "db-kingbase-password-check"
description: "Kingbase密码策略与弱密码检测技能。核心能力：查询密码策略参数配置、核查密码复杂度扩展插件、检查密码加密方式、检查密码过期情况、发现空密码和匿名用户。适用场景：密码安全审计、密码策略合规检查、弱密码风险评估、密码策略评估。禁用场景：不修改密码、不修改密码策略、不锁定账号。"
version: "v1.0.0"
tags:
  - "db-security"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
  - name: "username"
    type: "string"
    required: false
    default: ""
    desc: "指定用户名（可选，为空则检查全部）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 密码策略与弱密码检测技能

> 负责Kingbase密码安全的全面审计：密码策略参数核查、密码复杂度扩展插件检查、密码加密方式评估、过期检测、空密码发现。本技能不执行字典比对爆破，仅基于系统参数和扩展状态做策略合规评估。

---

## 一、推理框架：密码安全诊断链

```
需要检查密码安全
        |
    核查密码策略参数
    /           \
  已配置策略    未配置策略
  |             |
核查复杂度扩展  建议启用策略
    |
检查加密方式
    |
检查过期账号
    |
检查空密码
    |
输出合规评估报告
```

### 1.1 密码安全检查清单

| 检查项 | 检查方式 | 安全基线 |
|--------|----------|----------|
| 密码加密算法 | `SHOW password_encryption;` | scram-sha-256（推荐） |
| 密码复杂度扩展 | `sys_available_extensions` | 建议启用 passwordcheck / sys_passwordcheck |
| 认证超时 | `SHOW authentication_timeout;` | 合理设置，防暴力破解 |
| 密码过期策略 | `sys_user.valuntil` | 高权限账号应设置有效期 |
| 空密码账号 | `sys_shadow` | 禁止空密码 |
| 超级用户数量 | `sys_roles` | 建议≤3个 |
| SSL认证 | `SHOW ssl;` | 建议启用SSL加密传输 |

---

## 二、密码策略参数核查

```sql
-- 查看当前密码加密算法
SHOW password_encryption;

-- 查看认证超时配置（防暴力破解，单位：秒）
SHOW authentication_timeout;

-- 查看连接失败延迟（防暴力破解）
SHOW log_connections;
SHOW log_disconnections;
SHOW log_hostname;

-- 查看SSL配置（密码传输加密）
SHOW ssl;
SHOW ssl_min_protocol_version;

-- 查看sys_hba.conf中配置的认证方法
SELECT line_number, type, database, user_name, address, auth_method
FROM sys_hba_file_rules
ORDER BY line_number;
```

---

## 三、密码复杂度扩展插件核查

```sql
-- 检查可用的密码相关扩展
SELECT name, comment, default_version, installed_version
FROM sys_available_extensions
WHERE name LIKE '%password%' 
   OR name LIKE '%passwordcheck%'
   OR name LIKE '%cracklib%'
   OR name LIKE '%sys_password%';

-- 检查已安装的密码相关扩展
SELECT extname, extversion, nspname
FROM sys_extension e
JOIN sys_namespace n ON e.extnamespace = n.oid
WHERE extname LIKE '%password%' 
   OR extname LIKE '%passwordcheck%'
   OR extname LIKE '%cracklib%';

-- 检查passwordcheck相关配置参数（如已安装扩展）
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name LIKE '%password%'
ORDER BY name;
```

> **说明**：Kingbase 的密码复杂度检查依赖扩展插件（如 `passwordcheck` 或 `sys_passwordcheck`）。
> - 未安装扩展：仅能核查密码加密方式和策略参数，无法做复杂度字典校验
> - 已安装扩展：可检查扩展参数配置，评估密码强度规则是否生效
> - 本技能**不执行密码字典比对爆破**，弱密码风险通过策略配置合规性间接评估

---

## 四、密码加密方式评估

```sql
-- 检查sys_authid中的认证信息（需超级用户权限）
SELECT rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb, rolcanlogin,
       rolconnlimit,
       CASE
           WHEN rolpassword IS NULL THEN '空密码/未设置'
           WHEN rolpassword LIKE 'md5%' THEN 'MD5加密（建议升级）'
           WHEN rolpassword LIKE 'SCRAM-SHA-256%' THEN 'SCRAM-SHA-256（推荐）'
           ELSE '其他加密方式'
       END AS password_type,
       rolvaliduntil AS valid_until
FROM sys_authid
WHERE rolcanlogin
  AND rolname NOT LIKE 'sys_%'
ORDER BY rolsuper DESC, rolname;

-- 检查sys_shadow中的密码状态（需超级用户权限）
SELECT usename, usesysid,
       CASE 
           WHEN passwd IS NULL OR passwd = '' THEN '空密码【高危】'
           WHEN passwd LIKE 'md5%' THEN 'MD5加密（建议升级为SCRAM）'
           WHEN passwd LIKE 'SCRAM-SHA-256%' THEN 'SCRAM-SHA-256（推荐）'
           ELSE '其他加密方式'
       END AS password_type,
       valuntil,
       useconfig
FROM sys_shadow
WHERE usename NOT LIKE 'sys_%'
ORDER BY usename;

-- 统计加密方式分布
SELECT 
    CASE 
        WHEN rolpassword IS NULL THEN '空密码/未设置'
        WHEN rolpassword LIKE 'md5%' THEN 'MD5'
        WHEN rolpassword LIKE 'SCRAM-SHA-256%' THEN 'SCRAM-SHA-256'
        ELSE '其他'
    END AS encryption_type,
    COUNT(*) AS user_count
FROM sys_authid
WHERE rolcanlogin
  AND rolname NOT LIKE 'sys_%'
GROUP BY encryption_type
ORDER BY user_count DESC;
```

---

## 五、密码过期检查

```sql
-- 查看所有可登录账号的密码有效期
SELECT 
    usename,
    valuntil,
    CASE 
        WHEN valuntil IS NULL THEN '无过期限制（建议设置）'
        WHEN valuntil < NOW() THEN '已过期【高危】'
        WHEN valuntil - NOW() < interval '7 days' THEN '即将过期（7天内）'
        WHEN valuntil - NOW() < interval '30 days' THEN '即将过期（30天内）'
        ELSE '正常'
    END AS expiry_status,
    ROUND(EXTRACT(EPOCH FROM (valuntil - NOW())) / 86400) AS days_remaining
FROM sys_user
WHERE usename NOT LIKE 'sys_%'
ORDER BY valuntil NULLS LAST;

-- 已过期账号
SELECT usename, valuntil
FROM sys_user
WHERE valuntil IS NOT NULL
  AND valuntil < NOW()
  AND usename NOT LIKE 'sys_%'
ORDER BY valuntil;

-- 高权限账号过期检查
SELECT u.usename, u.valuntil,
       CASE WHEN a.rolsuper THEN '超级用户' ELSE '普通' END AS role_level
FROM sys_user u
JOIN sys_authid a ON u.usename = a.rolname
WHERE a.rolsuper OR a.rolcreaterole
ORDER BY u.valuntil NULLS LAST;
```

---

## 六、空密码与匿名用户检测

```sql
-- 检查密码从未设置或可能为空的账号（需超级用户权限）
SELECT usename, passwd, valuntil
FROM sys_shadow
WHERE passwd IS NULL OR passwd = '';

-- 通过sys_authid检查（需超级用户权限）
SELECT rolname, rolsuper, rolcanlogin
FROM sys_authid
WHERE rolcanlogin
  AND (rolpassword IS NULL OR rolpassword = '');

-- 检查名称类似测试/默认/匿名的账号
SELECT rolname, rolsuper, rolcreatedb, rolcanlogin
FROM sys_roles
WHERE rolcanlogin
  AND rolname IN ('test', 'admin', 'root', 'user', 'demo', 'guest', 'anonymous', '', 'sa')
ORDER BY rolname;

-- 统计超级用户数量（建议≤3个）
SELECT COUNT(*) AS superuser_count
FROM sys_roles
WHERE rolsuper;

-- 查看超级用户列表
SELECT rolname, rolsuper, rolcreaterole, rolcreatedb, rolcanlogin
FROM sys_roles
WHERE rolsuper
ORDER BY rolname;
```

---

## 七、密码安全合规评估报告模板

```
=== Kingbase密码安全合规评估报告 ===
【策略配置核查】
1. 密码加密算法：[MD5 / SCRAM-SHA-256 / 其他]  [合规/建议升级]
2. 密码复杂度扩展：[已安装passwordcheck / 未安装]  [合规/建议启用]
3. 认证超时：[X秒]  [合规/建议调整]
4. SSL传输加密：[开启/关闭]  [合规/建议开启]
5. sys_hba.conf认证方法：[trust/md5/scram-sha-256等]  [合规/需整改]

【账号安全核查】
6. 总账号数：X个，其中超级用户：Y个（建议≤3）[合规/告警]
7. 空密码账号：X个  [高危/无]
8. 已过期账号：X个  [高危/无]
9. 即将过期（30天内）：X个  [中危/无]
10. MD5加密账号：X个（建议升级SCRAM）[中危/无]

【综合评估】
- 合规等级：[A/B/C/D]
- 高危项数：X
- 中危项数：X
- 建议优先整改项：...
```

---

## 八、异常处理与边界

- 本技能所有查询在统一入口封装异常捕获，捕获连接/权限/语法异常后返回结构化错误（错误码+中文说明），不对外暴露原始堆栈。
- 权限不足：返回 `{status:warning, code:PERM_DENY, message:"当前账号缺少查看sys_authid/sys_shadow的权限，部分检查项无法执行，建议使用超级用户账号重新检查"}`。
- 扩展未安装：返回 `{status:warning, code:EXT_MISSING, message:"未检测到passwordcheck等密码复杂度扩展，无法做密码强度校验，建议安装扩展以增强密码安全管控"}`。
- 本技能**不执行密码字典比对、不做暴力破解测试**，弱密码风险通过策略配置合规性和加密方式间接评估。
- 本技能安全等级为 query，仅执行查询评估，不修改任何密码或策略配置。

> **适用场景**: 密码安全审计、密码策略合规检查、弱密码风险评估、等保测评密码项核查
