# MySQL 登录失败锁定策略 说明文档

## 能力简介
检查并配置 MySQL 账号级登录失败自动锁定策略（FAILED_LOGIN_ATTEMPTS 与 PASSWORD_LOCK_TIME），满足等保 2.0「身份鉴别—登录失败处理」要求，防范口令暴力破解。变更通过 ALTER USER 设置并全部可回滚（记录变更前策略值）。

## 适用场景
- 等保 2.0 三级身份鉴别项整改（登录失败处理/锁定）
- 防暴力破解加固，统一配置账号自动锁定策略
- 新实例上线前账号安全基线配置
- 合规巡检发现未配置登录失败锁定的整改

## 触发话术
- "配置 MySQL 登录失败 5 次锁定 1 小时"
- "等保整改，给账号加上登录失败锁定策略"
- "检查哪些账号没有设置失败锁定"
- "把暴力破解防护的锁定策略统一配上"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL 实例端口 |
| target_user | string | 否 | | 目标账号（user@host，可选；不传则检查全部账号当前锁定策略） |
| max_attempts | integer | 否 | 5 | 允许的最大连续登录失败次数（FAILED_LOGIN_ATTEMPTS） |
| lock_hours | integer | 否 | 1 | 锁定持续时间（小时，PASSWORD_LOCK_TIME）；0=锁定至手动解锁 |

## 输出示例
```
=== 登录失败锁定策略报告 ===
[变更前] app_user@'10.%': FAILED_LOGIN_ATTEMPTS=0, PASSWORD_LOCK_TIME=0(未启用)
[操作] ALTER USER 'app_user'@'10.%' FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1;
[变更后] FAILED_LOGIN_ATTEMPTS=5, PASSWORD_LOCK_TIME=1(小时)
[回滚] ALTER USER 'app_user'@'10.%' FAILED_LOGIN_ATTEMPTS 0 PASSWORD_LOCK_TIME 0;
结论: 已满足等保2.0登录失败处理(5次失败锁定1小时)要求
```

## 安全边界
- 安全等级 modify，仅执行可逆的账号锁定策略调整（ALTER USER ... FAILED_LOGIN_ATTEMPTS/PASSWORD_LOCK_TIME），不触及业务数据。
- 变更前自动记录原策略值，失败或异常立即回滚到原值。
- 本技能不手动锁定/解锁单个账号（移交 db-mysql-account-manage），不重置密码。

## 禁用场景
- 不手动锁定/解锁单个账号（移交 db-mysql-account-manage）
- 不重置账号密码
- 不修改除 FAILED_LOGIN_ATTEMPTS / PASSWORD_LOCK_TIME 之外的账号属性
- 不调用其他 Skill

## 版本记录
- 2026-08-17 初版：出厂预置，登录失败锁定策略检查与配置（FAILED_LOGIN_ATTEMPTS/PASSWORD_LOCK_TIME），轻量可逆 modify，填补等保2.0登录失败处理空白。
