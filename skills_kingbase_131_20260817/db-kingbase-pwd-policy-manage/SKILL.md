---
name: db-kingbase-pwd-policy-manage
description: "管理 Kingbase 密码安全策略（复杂度/过期/失败锁定/加密算法），满足等保身份鉴别要求。适用场景：等保 2.0 三级"身份鉴别"落地、弱口令治理、口令生命周期管理。禁用场景：不重置具体用户口令、不修改三权分立开关、不改 sys_hba 接入规则。"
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
  - name: param_name
    type: string
    description: "目标密码策略参数名"
    required: false
  - name: param_value
    type: string
    description: "目标参数值"
    required: false
support_db: kingbase
safe_level: modify
author: "出厂预置"
update_time: 2026-08-17
---

# 核心能力
对 KingbaseES 密码安全策略参数进行轻量、可回滚的配置，覆盖复杂度（长度/大小写/数字/特殊字符）、复用限制、有效期、失败锁定、口令加密算法，落实等保 2.0 三级"身份鉴别"条款。三权分立下由**安全管理员（SYSSSO）**统一维护。

# 操作步骤
## 1. 现状核查（先查后改）
```sql
SHOW password_min_length;
SHOW password_min_uppercase;
SHOW password_min_lowercase;
SHOW password_min_digit;
SHOW password_min_special;
SHOW password_reuse_max;
SHOW password_effect_time;
SHOW password_max_fail_count;
SHOW password_lock_time;
SHOW password_encryption;
SHOW password_complexity;
```
> 变更前用上述语句导出全部当前值作为回滚备份。

## 2. 配置策略（SYSSSO 执行）
```sql
-- 复杂度
ALTER SYSTEM SET password_min_length = 10;
ALTER SYSTEM SET password_min_uppercase = 1;
ALTER SYSTEM SET password_min_lowercase = 1;
ALTER SYSTEM SET password_min_digit = 1;
ALTER SYSTEM SET password_min_special = 1;
-- 复用与有效期
ALTER SYSTEM SET password_reuse_max = 5;       -- 不能复用最近 5 次
ALTER SYSTEM SET password_effect_time = 90;     -- 90 天过期
-- 失败锁定
ALTER SYSTEM SET password_max_fail_count = 5;   -- 连续失败 5 次锁
ALTER SYSTEM SET password_lock_time = 30;       -- 锁定 30 分钟
-- 加密算法（推荐 scram-sha-256；国密版可设 sm3）
ALTER SYSTEM SET password_encryption = 'scram-sha-256';
-- 开启内置复杂度校验插件
ALTER SYSTEM SET password_complexity = 'kingbase_password_check';
-- 重载生效
SELECT sys_reload_conf();
```

## 3. 校验生效
```sql
-- 尝试创建弱口令用户应被拒绝
CREATE USER test_weak WITH PASSWORD '123';  -- 期望报错：长度/复杂度不足
```

# 三权分立与权限要点
- 密码策略参数属安全策略，三权分立下**只能由 SYSSSO** 通过 `ALTER SYSTEM SET` + `sys_reload_conf()` 修改；SYSDBA 无此权限。
- 以 SYSSSO 登录：`ksql -U SYSSSO -d {db_name}`。
- 参数多存于 `sys_security.conf`（或 `sys_kingbase.conf`），`ALTER SYSTEM` 写入后重载即可。

# 与 Oracle / PostgreSQL 差异
- **vs Oracle**：Oracle 用 **PROFILE** 管理（`PASSWORD_VERIFY_FUNCTION`、`FAILED_LOGIN_ATTEMPTS`、`PASSWORD_LIFE_TIME`、`PASSWORD_REUSE_MAX`），且需 `ALTER PROFILE`；Kingbase 用 GUC 参数 + SYSSSO 集中管控，配置更扁平、贴合三权分立。
- **vs PostgreSQL**：PG 社区无内置密码复杂度/过期/锁定参数，依赖 `passwordcheck` 插件 + 外部 cron；Kingbase 原生内置上述参数与失败锁定机制。

# 安全边界与回滚
- 本技能只调密码策略参数，**不**重置具体用户口令、不调三权分立、不改 hba。
- 回滚方式：变更前 `SHOW` 导出全部参数原值；出错时按原值 `ALTER SYSTEM SET ...` 还原并 `sys_reload_conf()`。
- 修改 `password_effect_time`/`password_max_fail_count` 会影响存量用户登录，须在维护窗口评估存量账号到期与锁定风险。
