---
name: "db-kingbase-ssl-check"
description: "Kingbase SSL/TLS传输加密配置检查技能。核心能力：检查ssl/ssl_cert_file/ssl_key_file/ssl_ca_file配置、sys_stat_ssl连接加密状态、证书有效性、客户端SSL强制策略。适用场景：传输加密合规检查、等保/GDPR传输加密项预检、强制SSL连接评估。禁用场景：不替换/重新生成证书、不修改SSL配置、仅只读检查与建议。"
version: "v1.0.0"
tags:
  - "db-security"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "check_scope"
    type: "string"
    required: false
    default: "all"
    desc: "检查范围：config/status/cert/client/all"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase SSL/TLS 传输加密配置检查

> 对Kingbase实例的SSL/TLS传输加密配置做全景只读检查，覆盖SSL开关、证书文件、CA文件、连接加密状态、客户端强制策略，产出合规评估与整改建议。

---

## 一、推理框架：SSL安全诊断链

```
需要检查Kingbase SSL/TLS加密
        |
    检查SSL总开关
    /             \
  ssl=on          ssl=off
  |               |
检查证书完整性    评估是否需要启用
  |               |
检查CA链路        检查sys_hba.conf hostssl
  |               |
验证连接加密      给出启用建议
  |
检查证书有效期
  |
输出合规报告
```

### 1.1 SSL安全检查清单

| 检查项 | 检查方式 | 安全基线 |
|--------|----------|----------|
| SSL开关 | `sys_settings`查ssl | 生产环境必须on |
| 证书文件 | `sys_settings`查ssl_cert_file | 文件存在且可读 |
| 私钥文件 | `sys_settings`查ssl_key_file | 文件存在且权限600 |
| CA文件 | `sys_settings`查ssl_ca_file | 已配置CA |
| 最小协议版本 | `sys_settings`查ssl_min_protocol_version | TLSv1.2及以上 |
| 连接加密状态 | `sys_stat_ssl` | 所有连接均加密 |
| 客户端强制 | `sys_hba.conf`检查 | 生产建议hostssl |

---

## 二、SSL配置查询

```sql
-- 查询SSL总开关与核心配置
SELECT
    name, setting, context, short_desc
FROM sys_settings
WHERE name IN (
    'ssl',
    'ssl_cert_file',
    'ssl_key_file',
    'ssl_ca_file',
    'ssl_crl_file',
    'ssl_min_protocol_version',
    'ssl_max_protocol_version',
    'ssl_ciphers',
    'ssl_prefer_server_ciphers',
    'ssl_ecdh_curve',
    'ssl_dh_params_file',
    'ssl_passphrase_command'
)
ORDER BY name;

-- 查询SSL是否启用
SHOW ssl;

-- 查询证书文件路径
SHOW ssl_cert_file;
SHOW ssl_key_file;
SHOW ssl_ca_file;

-- 查询最小TLS协议版本
SHOW ssl_min_protocol_version;
SHOW ssl_max_protocol_version;

-- 查询密码套件配置
SHOW ssl_ciphers;
SHOW ssl_prefer_server_ciphers;
```

---

## 三、连接加密状态检查

```sql
-- 查询所有当前连接的SSL加密状态（sys_stat_ssl）
SELECT
    s.pid,
    s.usename,
    s.datname,
    s.client_addr,
    s.state,
    ssl.ssl,
    ssl.version,
    ssl.cipher,
    ssl.bits,
    ssl.compression,
    ssl.client_dn,
    ssl.client_serial,
    ssl.issuer_dn
FROM sys_stat_activity s
LEFT JOIN sys_stat_ssl ssl ON s.pid = ssl.pid
WHERE s.pid <> sys_backend_pid()
ORDER BY ssl.ssl DESC, s.pid;

-- 统计加密连接与未加密连接数量
SELECT
    CASE WHEN ssl.ssl THEN 'SSL加密' ELSE '未加密' END AS connection_type,
    COUNT(*) AS connection_count
FROM sys_stat_activity s
LEFT JOIN sys_stat_ssl ssl ON s.pid = ssl.pid
WHERE s.pid <> sys_backend_pid()
GROUP BY ssl.ssl
ORDER BY connection_type;

-- 查找未使用SSL的远程连接（安全风险）
SELECT
    s.pid,
    s.usename,
    s.datname,
    s.client_addr,
    s.application_name,
    s.state,
    left(s.query, 100) AS query_text
FROM sys_stat_activity s
LEFT JOIN sys_stat_ssl ssl ON s.pid = ssl.pid
WHERE s.pid <> sys_backend_pid()
  AND (ssl.ssl IS NULL OR ssl.ssl = false)
  AND s.client_addr IS NOT NULL
  AND s.client_addr NOT IN ('127.0.0.1', '::1')
ORDER BY s.pid;
```

---

## 四、客户端SSL强制策略检查

```sql
-- 检查sys_hba.conf中的SSL强制策略（通过sys_hba_file_rules视图）
SELECT
    line_number,
    type,
    database,
    user_name,
    address,
    netmask,
    auth_method,
    ssl_in_use,
    connection_type
FROM sys_hba_file_rules
WHERE connection_type = 'host'
ORDER BY line_number;

-- 查找使用非SSL认证的远程连接规则（风险项）
SELECT
    line_number,
    type,
    database,
    user_name,
    address,
    auth_method,
    ssl_in_use
FROM sys_hba_file_rules
WHERE connection_type = 'host'
  AND ssl_in_use = false
ORDER BY line_number;

-- 检查是否有hostssl/hostnossl规则
SELECT
    line_number,
    type,
    database,
    user_name,
    address,
    auth_method,
    connection_type
FROM sys_hba_file_rules
WHERE connection_type IN ('hostssl', 'hostnossl')
ORDER BY line_number;
```

---

## 五、证书有效期检查（OS层）

```bash
# 查看服务器证书有效期
openssl x509 -in $KINGBASE_DATA/server.crt -noout -dates -subject -issuer

# 查看CA证书有效期
openssl x509 -in $KINGBASE_DATA/root.crt -noout -dates -subject -issuer

# 检查证书链是否完整
openssl verify -CAfile $KINGBASE_DATA/root.crt $KINGBASE_DATA/server.crt

# 查看私钥文件权限（应为600）
ls -la $KINGBASE_DATA/server.key
```

---

## 六、SSL合规评估矩阵

| 评估维度 | 检查方法 | 合规标准 | 风险等级 |
|----------|----------|----------|----------|
| SSL启用 | `SHOW ssl` | on | 未启用=高危 |
| 证书有效 | OS层openssl检查 | 未过期 | 过期=高危 |
| 最小协议 | `SHOW ssl_min_protocol_version` | TLSv1.2+ | TLSv1.0=中危 |
| 私钥权限 | OS层ls检查 | 600 | 644=高危 |
| 远程强制 | sys_hba_file_rules | hostssl | 无强制=中危 |
| 加密连接比 | sys_stat_ssl统计 | 100% | <100%=中危 |

---

## 七、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-ssl-check:
- "SSL" / "TLS" / "传输加密" / "加密连接"
- "证书" / "证书过期" / "CA证书"
- "等保" / "GDPR" / "合规检查" / "传输安全"
- "强制SSL" / "hostssl" / "加密审计"
```
