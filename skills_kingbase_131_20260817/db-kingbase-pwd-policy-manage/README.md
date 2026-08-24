# db-kingbase-pwd-policy-manage
## 能力简介
轻量管理 KingbaseES 密码安全策略参数（复杂度/复用/有效期/失败锁定/加密算法），满足等保 2.0 三级"身份鉴别"要求。三权分立下由安全管理员（SYSSSO）统一维护，配置可回滚。

## 适用场景
- 等保三级身份鉴别条款落地。
- 弱口令治理、口令生命周期管理。
- 失败登录锁定防爆破。
- 强制 scram-sha-256 / 国密 sm3 加密存储。

## 触发话术
- "把密码最小长度调到 10 位并强制大小写数字"
- "配置密码 90 天过期、5 次失败锁定"
- "开启密码复杂度校验"
- "看看现在密码策略怎么设的"
- "强制口令用 scram-sha-256 存储"

## 入参说明
- instance_host（可选）：目标实例主机。
- db_name（可选）：目标数据库名。
- port（可选）：端口，默认 54321。
- param_name（可选）：目标密码策略参数名。
- param_value（可选）：目标参数值。

## 输出示例
```
password_min_length     = 10
password_min_uppercase  = 1
password_min_digit      = 1
password_effect_time    = 90
password_max_fail_count = 5
password_encryption     = scram-sha-256
已 sys_reload_conf() 生效；创建弱口令用户被拒绝。
```

## 安全边界
仅配置密码策略参数；不重置具体用户口令、不调三权分立、不改 hba 接入规则；参数修改须以 SYSSSO 身份执行。

## 禁用场景
- 不修改三权分立开关、不重置用户口令、不调整审计/RLS 策略。
- 回滚方式：变更前 SHOW 导出全部参数原值，出错时按原值 ALTER SYSTEM SET 还原并 sys_reload_conf()；调整有效期/锁定参数须评估存量账号影响。

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
