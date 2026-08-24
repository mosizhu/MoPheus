---
name: "db-mysql-ssl-check"
description: "MySQL SSL/TLS传输加密配置检查与整改（轻量可控变更）技能。单一职责：检查证书状态与SSL能力、REQUIRE SSL/X509 用户约束、require_secure_transport，并按需执行可逆的传输加密强制整改。适用场景：传输加密合规检查、强制SSL连接、为账号设置REQUIRE SSL/X509、等保/GDPR传输加密项整改。禁用场景：不替换/重新生成服务器证书文件（属OS级高危操作，仅检查与建议）；变更仅限ALTER USER REQUIRE与SET PERSIST require_secure_transport，且必须可回滚；不调用其他Skill。"
version: "v1.0.0"
tags: db-security
params:
  - name: instance_host
    type: string
    required: true
    default: ""
    desc: 目标 MySQL 实例地址（host:port）
  - name: instance_port
    type: integer
    required: false
    default: 3306
    desc: MySQL 实例端口
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL SSL/TLS 传输加密检查与整改

> 单一职责：检查 SSL/TLS 传输加密配置，按需执行轻量、可逆的传输加密强制整改。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 证书状态与 SSL 能力检查、用户 REQUIRE SSL/X509 约束核查、require_secure_transport 检查；可逆整改（ALTER USER REQUIRE / SET PERSIST）。

## 适用场景
- 传输加密合规检查、强制 SSL 连接、为账号设置 REQUIRE SSL/X509、等保/GDPR 传输加密项整改。

## 禁用场景 / 安全边界
- 不替换/重新生成服务器证书文件（OS 级高危，仅检查与建议）。
- 变更仅限 ALTER USER REQUIRE 与 SET PERSIST require_secure_transport，必须可回滚。
- 不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化步骤）
1. 检查 SSL 能力与证书状态（have_ssl、ssl_* 变量、当前连接加密状态）。
2. 检查用户层 REQUIRE 约束与全局 require_secure_transport。
3. （可选整改）执行可逆配置，验证后输出前后对照与回滚命令。

## 一、SSL 状态与证书检查（只读）
```sql
SHOW VARIABLES LIKE 'have_ssl';
SHOW VARIABLES LIKE 'ssl_ca';
SHOW VARIABLES LIKE 'ssl_cert';
SHOW VARIABLES LIKE 'ssl_key';
SHOW VARIABLES LIKE 'require_secure_transport';
-- 当前连接是否加密
SELECT ssl_cipher, ssl_version FROM performance_schema.session_status WHERE VARIABLE_NAME IN ('Ssl_cipher','Ssl_version');
-- 用户层 REQUIRE 约束
SELECT user, host,
    CASE WHEN COALESCE(ssL_type,'') = '' THEN '无SSL要求' ELSE ssl_type END AS require_type
FROM mysql.user;
```

## 二、标准化轻量变更能力（可回滚）

### 变更前安全检查清单
- [ ] 确认服务器端证书已正确配置（have_ssl=YES），否则强制传输会导致连接失败。
- [ ] 记录变更前用户 REQUIRE 约束与 require_secure_transport 当前值（用于回滚）。
- [ ] 确认应用侧已支持 SSL 连接，避免全量强制后业务中断。

### 为账号设置 REQUIRE SSL（可逆）
```sql
-- 整改：要求某账号必须 SSL 连接
ALTER USER 'app_user'@'10.%' REQUIRE SSL;
-- 验证
SHOW GRANTS FOR 'app_user'@'10.%';
-- 回滚：取消 SSL 要求
ALTER USER 'app_user'@'10.%' REQUIRE NONE;
```

### 为账号设置 REQUIRE X509（更强，可逆）
```sql
ALTER USER 'app_user'@'10.%' REQUIRE X509;
-- 回滚
ALTER USER 'app_user'@'10.%' REQUIRE NONE;
```

### 全局强制安全传输（可逆，谨慎）
```sql
SET PERSIST require_secure_transport = 'ON';
-- 回滚
SET PERSIST require_secure_transport = 'OFF';
```

## 异常处理
- 若 require_secure_transport=ON 后应用连接失败，立即回滚为 OFF 并核查证书与驱动。
- 查询/变更失败捕获异常，提示检查连接与权限，不向上抛出原始堆栈。

## 输出格式
- 结构化输出：SSL 状态与证书清单 + 用户 REQUIRE 约束 + （如整改）变更前后对照与回滚命令。
