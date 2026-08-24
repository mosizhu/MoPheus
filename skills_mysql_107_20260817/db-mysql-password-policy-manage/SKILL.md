---
name: "db-mysql-password-policy-manage"
description: "MySQL密码策略合规配置与调优（轻量可控变更）技能。单一职责：检查并配置validate_password密码复杂度策略（长度/大小写/数字/特殊字符/策略级别）与default_password_lifetime定期更换策略，确保满足等保2.0身份鉴别中口令复杂度与定期更换要求。适用场景：密码策略合规加固、等保2.0身份鉴别项整改、弱口令治理配套策略配置。禁用场景：不重置/修改单个账号密码（移交db-mysql-account-manage、db-mysql-password-check）；不创建/删除账号；变更仅限SET PERSIST validate_password.*与default_password_lifetime，必须可回滚；不调用其他Skill。"
version: "v1.0.0"
tags: "db-security"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "policy_level"
    type: "string"
    required: false
    default: "STRONG"
    desc: "密码复杂度级别：LOW / MEDIUM / STRONG（对应validate_password.policy）"
  - name: "min_length"
    type: "integer"
    required: false
    default: 12
    desc: "密码最小长度（validate_password.length）"
  - name: "max_lifetime_days"
    type: "integer"
    required: false
    default: 90
    desc: "密码最长有效期天数（default_password_lifetime，0表示不强制过期）"
support_db: "mysql"
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 密码策略合规配置

> 单一职责：检查并配置 validate_password 密码复杂度策略与 default_password_lifetime 定期更换策略，确保满足等保 2.0 身份鉴别要求。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 检查当前密码策略配置；按需配置 validate_password（policy/length/mixed_case_count/number_count/special_char_count）与 default_password_lifetime；变更全部可回滚。

## 适用场景
- 等保 2.0 三级身份鉴别项整改（口令复杂度、定期更换）
- 弱口令治理配套策略加固（策略配置，非单账号改密）
- 新实例上线前密码策略基线配置

## 禁用场景 / 安全边界
- 不重置、不修改单个账号密码（移交 db-mysql-account-manage、db-mysql-password-check）
- 不创建、不删除账号
- 变更仅限 SET PERSIST validate_password.* 与 default_password_lifetime，必须可回滚
- 不调用其他 Skill；仅按需手动触发

## 执行逻辑（轻量化步骤）
1. 检查当前密码策略（validate_password 系列、default_password_lifetime）
2. （可选整改）按核查清单使用 SET PERSIST 配置策略，验证后输出前后对照与回滚命令

## 一、当前策略检查（只读）
```sql
SHOW VARIABLES LIKE 'validate_password%';
SHOW VARIABLES LIKE 'default_password_lifetime';
-- 8.0 之前版本字段名可能为 validate_password_policy / validate_password_length
```

## 二、标准化轻量变更能力（可回滚）

### 变更前安全检查清单
- [ ] 确认实例版本支持 validate_password 插件（5.7+/8.0 社区版与企业版均支持）
- [ ] 记录变更前各策略实际值（用于回滚）
- [ ] 确认新策略不影响既有账号登录（已存在的弱密码账号不会被强制改密，仅影响后续密码修改）
- [ ] 使用 SET PERSIST（持久化且可回退），禁止直接改配置文件

### 配置密码复杂度策略（可逆）
```sql
-- 整改：STRONG 策略、最小长度 12、含大小写/数字/特殊字符
SET PERSIST validate_password.policy = 'STRONG';
SET PERSIST validate_password.length = 12;
SET PERSIST validate_password.mixed_case_count = 1;
SET PERSIST validate_password.number_count = 1;
SET PERSIST validate_password.special_char_count = 1;
-- 回滚：恢复变更前记录的原值
-- SET PERSIST validate_password.policy = '<原值>'; ...
```

### 配置定期更换策略（可逆）
```sql
-- 整改：密码最长有效期 90 天
SET PERSIST default_password_lifetime = 90;
-- 回滚
SET PERSIST default_password_lifetime = <原值>;
-- 对需立即生效的历史账号（可选，谨慎）
-- ALTER USER 'app_user'@'10.%' PASSWORD EXPIRE INTERVAL 90 DAY;
```

## 异常处理
- 若 validate_password 插件未加载，提示先安装/加载插件（属变更，需运维窗口），不强制代执行
- 变更失败捕获异常，提示检查权限，不向上抛出原始堆栈；失败回滚到变更前状态

## 输出格式
- 结构化输出：变更前策略 + 执行操作 + 变更后策略 + 回滚命令 + 合规结论
