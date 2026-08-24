# MySQL 密码策略合规配置 说明文档

## 能力简介
检查并配置 MySQL 密码复杂度策略（validate_password 插件：长度、大小写、数字、特殊字符、策略级别）与密码定期更换策略（default_password_lifetime），确保满足等保 2.0「身份鉴别」中口令复杂度与定期更换要求。变更通过 SET PERSIST 持久化且全部可回滚。

## 适用场景
- 等保 2.0 三级身份鉴别项整改（口令复杂度、定期更换）
- 弱口令治理的配套策略加固（策略配置，非单账号改密）
- 新实例上线前密码策略基线配置
- 合规巡检发现密码策略不满足要求时的标准化整改

## 触发话术
- "帮我把 MySQL 的密码复杂度策略调到 STRONG、最小长度 12 位"
- "配置密码 90 天定期更换策略"
- "等保整改，把 validate_password 策略合规化"
- "检查当前实例的密码策略配置是否达标"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL 实例端口 |
| policy_level | string | 否 | STRONG | 密码复杂度级别：LOW / MEDIUM / STRONG |
| min_length | integer | 否 | 12 | 密码最小长度（validate_password.length） |
| max_lifetime_days | integer | 否 | 90 | 密码最长有效期天数（default_password_lifetime，0=不强制过期） |

## 输出示例
```
=== 密码策略配置报告 ===
[变更前] validate_password.policy=MEDIUM, length=8, lifetime=0(不强制)
[操作] SET PERSIST validate_password.policy='STRONG'; SET PERSIST validate_password.length=12; SET PERSIST default_password_lifetime=90;
[变更后] validate_password.policy=STRONG, length=12, lifetime=90
[回滚] SET PERSIST validate_password.policy='MEDIUM'; ...（记录的原值）
结论: 已满足等保2.0口令复杂度(STRONG,≥12位)与定期更换(90天)要求
```

## 安全边界
- 安全等级 modify，仅执行可逆的密码策略参数调整（SET PERSIST），不触及业务数据。
- 变更前自动记录原策略值，失败或异常立即回滚到原值。
- 本技能不重置/修改任何单个账号密码，不创建/删除账号。

## 禁用场景
- 不重置、不修改单个账号密码（移交 db-mysql-account-manage / db-mysql-password-check）
- 不创建、不删除账号
- 不修改除 validate_password.* 与 default_password_lifetime 之外的实例参数
- 不调用其他 Skill

## 版本记录
- 2026-08-17 初版：出厂预置，密码策略合规配置与调优（validate_password + 定期更换），轻量可逆 modify，填补 password-check 仅检测不配置的空白。
