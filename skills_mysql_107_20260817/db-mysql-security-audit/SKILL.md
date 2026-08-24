---
name: "db-mysql-security-audit"
description: "MySQL安全基线综合审计技能。认证、网络、配置、数据安全、审计5维度全面检查，对照等保2.0/CIS基准输出合规报告。禁用场景：不修改任何安全配置、仅只读检查与评估、不调用其他Skill。"
version: "v1.0.0"
tags: db-security
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "audit_scope"
    type: "string"
    required: false
    default: "all"
    desc: "审计范围：all（全部）/auth（认证）/network（网络）/config（配置）/data（数据安全）/audit（审计日志）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---
# MySQL 安全基线综合审计

## 核心能力

从认证安全、网络安全、配置安全、数据安全、审计日志5个维度全面检查MySQL安全基线，对照等保2.0三级要求和CIS MySQL Benchmark输出合规报告。

## 适用场景

- 安全合规检查
- 等保2.0测评预检
- CIS基准对照
- 上线前安全评审

## 禁用场景

- 不修改任何安全配置
- 仅只读检查与评估

## 审计查询参考

### 1. 认证安全（20分）

```sql
-- 密码策略
SHOW VARIABLES LIKE 'validate_password%';
SHOW VARIABLES LIKE 'default_password_lifetime';
SHOW VARIABLES LIKE 'default_authentication_plugin';

-- 空密码检查
SELECT user, host, authentication_string
FROM mysql.user
WHERE authentication_string = '' OR authentication_string IS NULL;

-- 弱密码检查
SELECT user, host
FROM mysql.user
WHERE user IN ('root','admin','test') AND host = '%';

-- 密码过期检查
SELECT user, host, password_expired, password_last_changed
FROM mysql.user
WHERE password_expired = 'N' AND password_last_changed < DATE_SUB(NOW(), INTERVAL 90 DAY);
```

### 2. 网络安全（20分）

```sql
-- 监听地址
SHOW VARIABLES LIKE 'bind_address';
SHOW VARIABLES LIKE 'skip_networking';
SHOW VARIABLES LIKE 'port';

-- SSL配置
SHOW VARIABLES LIKE 'have_ssl';
SHOW VARIABLES LIKE 'ssl%';
SHOW STATUS LIKE 'Ssl_cipher';

-- 连接来源
SELECT host, user FROM mysql.user WHERE host = '%';
SELECT host, user FROM mysql.user WHERE host LIKE '%.%.%.%';

-- require_secure_transport
SHOW VARIABLES LIKE 'require_secure_transport';
```

### 3. 配置安全（20分）

```sql
-- 安全相关参数
SHOW VARIABLES LIKE 'sql_mode';
SHOW VARIABLES LIKE 'local_infile';
SHOW VARIABLES LIKE 'secure_file_priv';
SHOW VARIABLES LIKE 'skip_show_database';
SHOW VARIABLES LIKE 'automatic_sp_privileges';

-- 危险参数检查
SHOW VARIABLES LIKE 'max_user_connections';
SHOW VARIABLES LIKE 'max_connections';
SHOW VARIABLES LIKE 'wait_timeout';
SHOW VARIABLES LIKE 'interactive_timeout';
```

### 4. 数据安全（20分）

```sql
-- TDE透明数据加密
SHOW VARIABLES LIKE '%keyring%';
SELECT TABLE_SCHEMA, TABLE_NAME, CREATE_OPTIONS
FROM information_schema.TABLES
WHERE CREATE_OPTIONS LIKE '%ENCRYPTED=YES%';

-- 敏感数据访问权限
SELECT user, host,
       GROUP_CONCAT(privilege_type SEPARATOR ', ') as privileges
FROM information_schema.USER_PRIVILEGES
WHERE user NOT IN ('root','mysql.sys','mysql.session','mysql.infoschema')
GROUP BY user, host;

-- FILE权限检查
SELECT user, host FROM mysql.user WHERE File_priv = 'Y';
SELECT user, host FROM mysql.user WHERE Super_priv = 'Y';
```

### 5. 审计日志（20分）

```sql
-- 审计插件
SHOW PLUGINS WHERE Name LIKE '%audit%';
SHOW VARIABLES LIKE '%audit%';

-- 通用查询日志
SHOW VARIABLES LIKE 'general_log';
SHOW VARIABLES LIKE 'general_log_file';

-- 错误日志
SHOW VARIABLES LIKE 'log_error';
SHOW VARIABLES LIKE 'log_error_verbosity';

-- Binlog（数据变更审计）
SHOW VARIABLES LIKE 'log_bin';
SHOW VARIABLES LIKE 'binlog_format';
SHOW VARIABLES LIKE 'binlog_row_image';
```

## 合规对照表

| 检查项 | 等保2.0要求 | CIS基准 | 当前状态 | 合规 |
|--------|-----------|---------|---------|------|
| 密码策略 | 必须 | ≥12位 | 评估 | ✓/✗ |
| 空密码 | 禁止 | 禁止 | 评估 | ✓/✗ |
| SSL传输 | 必须 | 推荐 | 评估 | ✓/✗ |
| TDE加密 | 推荐 | 推荐 | 评估 | ✓/✗ |
| 审计日志 | 必须 | 必须 | 评估 | ✓/✗ |
| 最小权限 | 必须 | 必须 | 评估 | ✓/✗ |
| FILE权限 | 禁止业务 | 禁止 | 评估 | ✓/✗ |
| 远程root | 禁止 | 禁止 | 评估 | ✓/✗ |

## 评分标准

| 总分 | 等级 | 状态 |
|------|------|------|
| 90-100 | A | 安全合规 |
| 75-89 | B | 基本合规，小改进 |
| 60-74 | C | 存在风险，需整改 |
| <60 | D | 安全不达标 |
