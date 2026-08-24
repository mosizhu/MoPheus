---
name: "db-dm-pwd-policy"
description: "达梦 DM8 口令策略检查与配置技能（轻量可回滚变更）。核心能力：查询并配置系统口令策略 PWD_POLICY 位掩码（1禁止同名 / 2长度≥9 / 4大写 / 8数字 / 16特殊字符），结合账号级 PASSWORD_LIFE_TIME / FAILED_LOGIN_ATTEMPS / PASSWORD_LOCK_TIME / IDLE_TIME 限制实现口令复杂度、有效期与失败锁定合规，对齐等保身份鉴别条款。适用场景：等保2.0三级身份鉴别预检、口令复杂度整改、口令定期更换与失败锁定配置。禁用场景：不删除账号、不修改表结构、不赋予高权限；变更仅影响新密码与新建账号及受限 LIMIT；不影响 SYS / SYSSSO / SYSAUDITOR。"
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
# 达梦 口令策略检查与配置

> 轻量可回滚变更（safe_level: modify）。检查并配置 PWD_POLICY 位掩码与账号级口令过期 / 失败锁定限制。所有修改可回滚到原值。自包含。

## PWD_POLICY 位掩码说明
| 位值 | 含义 |
|---|---|
| 1 | 禁止口令与用户名相同 |
| 2 | 口令长度不小于 9（受 PWD_MIN_LEN 约束） |
| 4 | 至少包含一个大写字母 (A-Z) |
| 8 | 至少包含一个数字 (0-9) |
| 16 | 至少包含一个标点符号 |
| 推荐组合 | 31 = 1+2+4+8+16（禁止同名+长度+大写+数字+特殊字符） |

> 注意：PWD_POLICY 仅对新创建用户与重置密码生效；存量用户沿用原策略（安全版可 ALTER USER ... PASSWORD_POLICY 按用户调整）。口令有效期与失败锁定由账号级 LIMIT 实现。

## 核心能力
- 查询并配置系统口令策略 PWD_POLICY（SF_GET_PARA_VALUE / SP_SET_PARA_VALUE）
- 配置账号级口令有效期（PASSWORD_LIFE_TIME）、失败锁定（FAILED_LOGIN_ATTEMPS / PASSWORD_LOCK_TIME）、空闲超时（IDLE_TIME）
- 对齐等保2.0 三级「身份鉴别」口令复杂度 / 定期更换 / 失败锁定条款

## 适用场景
- 等保2.0 三级身份鉴别预检与整改
- 口令复杂度策略配置
- 口令定期更换与失败锁定配置

## 禁用场景
- 不删除账号、不修改表结构、不赋予高权限
- 变更仅影响新密码与新建账号及受限 LIMIT
- 不影响 SYS / SYSSSO / SYSAUDITOR 系统账号

## 变更前检查清单
- [ ] 记录原 PWD_POLICY：`SELECT SF_GET_PARA_VALUE(1,'PWD_POLICY');`
- [ ] 记录涉及账号原 LIMIT：`SELECT USERNAME, PASSWORD_LIFE_TIME, FAILED_LOGIN_ATTEMPS, PASSWORD_LOCK_TIME, IDLE_TIME FROM DBA_PROFILES WHERE PROFILE='DEFAULT';`
- [ ] 确认变更仅影响新密码与新建账号，不影响现有会话
- [ ] 与等保口令复杂度条款对齐（长度≥8、定期更换、失败锁定）

## 操作模板

```sql
-- ========== 1. 查询当前系统口令策略 ==========
SELECT PARA_NAME, PARA_VALUE FROM V$DM_INI  WHERE PARA_NAME = 'PWD_POLICY';
SELECT SF_GET_PARA_VALUE(1,'PWD_POLICY');
SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'PWD_POLICY';

-- ========== 2. 查询口令最小长度等配套参数 ==========
SELECT PARA_NAME, PARA_VALUE FROM V$DM_INI WHERE PARA_NAME IN ('PWD_MIN_LEN','PWD_POLICY');

-- ========== 3. 查询各账号实际口令策略与状态 ==========
SELECT USERNAME, PASSWORD_POLICY, ACCOUNT_STATUS
  FROM DBA_USERS
 WHERE USERNAME NOT IN ('SYS','SYSTEM')
 ORDER BY USERNAME;

-- ========== 4. 设置系统口令策略为 31（scope=1 同时改内存与 dm.ini，动态参数即时生效） ==========
SP_SET_PARA_VALUE(1, 'PWD_POLICY', 31);

-- ========== 5. 对关键账号设置口令有效期 / 失败锁定 / 空闲超时 ==========
ALTER USER APP_USER LIMIT
  PASSWORD_LIFE_TIME 90
  FAILED_LOGIN_ATTEMPS 5
  PASSWORD_LOCK_TIME 30
  IDLE_TIME 30;
```

## 回滚方案
```sql
-- 回滚口令策略到原值（执行前务必记录原 PWD_POLICY）
SP_SET_PARA_VALUE(1, 'PWD_POLICY', <原值>);
-- 回滚账号口令限制到默认
ALTER USER APP_USER LIMIT
  PASSWORD_LIFE_TIME DEFAULT
  FAILED_LOGIN_ATTEMPS DEFAULT
  PASSWORD_LOCK_TIME DEFAULT
  IDLE_TIME DEFAULT;
```

## 安全边界
仅调整 PWD_POLICY 与账号口令过期 / 失败锁定 LIMIT，均为轻量可逆配置；不删除账号、不修改表结构、不赋予高权限；不影响 SYS / SYSSSO / SYSAUDITOR。

## 异常处理
- 新密码不合规（-6118 / 口令复杂度错误）：按 PWD_POLICY 提示调整新密码复杂度
- 参数非动态需重启：PWD_POLICY 为动态参数，scope=1 一般即时生效；若异常按原值回滚并重启确认
- PASSWORD_POLICY 仅安全版支持按用户改：非安全版依赖系统策略，账号级用 LIMIT 实现锁定 / 有效期

## 输出格式
```json
{
  "skill": "db-dm-pwd-policy",
  "instance": "<instance_host>:<instance_port>",
  "pwd_policy_before": 2,
  "pwd_policy_after": 31,
  "user_limit": { "PASSWORD_LIFE_TIME": 90, "FAILED_LOGIN_ATTEMPS": 5, "PASSWORD_LOCK_TIME": 30 },
  "rollback": "SP_SET_PARA_VALUE(1,'PWD_POLICY',2) / ALTER USER ... LIMIT ... DEFAULT",
  "status": "success"
}
```
