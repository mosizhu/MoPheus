---
name: "db-mysql-ssl-cert-monitor"
description: "MySQL SSL/TLS证书有效期与算法强度监控（纯只读）技能。单一职责：检查TLS协议版本配置（禁用TLS1.0/1.1）、当前连接协商的TLS版本与密码套件强度、并基于数据库侧状态变量与OS侧openssl只读命令建议预警服务器证书有效期，识别弱加密算法与即将过期的证书。适用场景：传输加密合规巡检、证书到期预警、等保/GDPR传输加密项核查、弱算法排查。禁用场景：不替换/重新生成/删除服务器证书文件（属OS级高危操作，仅检查与建议）；不修改SSL配置与用户REQUIRE约束（移交db-mysql-ssl-check）；不执行任何写操作（safe_level=query，纯只读监控）。"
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
  - name: "cert_path"
    type: "string"
    required: false
    default: ""
    desc: "服务器证书文件路径（可选，用于输出openssl只读校验命令；不传则仅做数据库侧检查）"
support_db: "mysql"
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL SSL/TLS 证书有效期与算法强度监控

> 单一职责：对 MySQL 传输层加密执行只读监控，检查 TLS 协议版本与密码套件强度、预警证书有效期。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 检查 tls_version 配置（禁用 TLS 1.0/1.1）、当前连接协商的 TLS 版本与密码套件强度、输出证书有效期只读核查建议（OS 侧 openssl），识别弱加密与证书到期风险。

## 适用场景
- 传输加密合规巡检（等保 2.0 / GDPR 传输加密项）
- 服务器证书到期预警，避免证书过期导致连接中断
- 弱 TLS 协议版本 / 弱密码套件排查

## 禁用场景 / 安全边界
- 不替换、不重新生成、不删除服务器证书文件（OS 级高危，仅检查与建议）
- 不修改 SSL 配置与用户 REQUIRE 约束（移交 db-mysql-ssl-check）
- 仅只读查询与只读建议，不执行任何写操作；不调用其他 Skill；仅按需手动触发

## 执行逻辑（轻量化只读步骤）
1. 检查 TLS 协议版本配置与当前连接协商版本/套件
2. 输出证书有效期只读核查命令（openssl，不修改证书）
3. 结构化输出算法强度评估与证书到期预警

## 一、TLS 协议版本与密码套件检查（只读）
```sql
SHOW VARIABLES LIKE 'tls_version';      -- 允许版本，建议仅 TLSv1.2,TLSv1.3
SHOW VARIABLES LIKE 'have_ssl';
SHOW STATUS LIKE 'Ssl_version';         -- 当前连接协商版本
SHOW STATUS LIKE 'Ssl_cipher';          -- 当前连接密码套件
SHOW STATUS LIKE 'Ssl_cipher_list';     -- 支持套件列表
SHOW VARIABLES LIKE 'ssl_cert';         -- 证书文件路径（用于输出 openssl 只读校验命令）
```

## 二、证书有效期只读核查建议（OS 侧，不修改）
```bash
# 由人工在授权环境执行（只读，不替换/不修改证书）
openssl x509 -in /path/to/server-cert.pem -noout -dates    # 查看 Not Before / Not After
openssl x509 -in /path/to/server-cert.pem -noout -enddate  # 重点关注到期日
# 建议：到期前 30 天预警并安排证书轮换（轮换属 OS 级变更，移交 ssl-check 建议流程）
```

## 三、算法强度评估要点
| 检查项 | 合规基线 | 风险 |
|--------|---------|------|
| tls_version 含 TLS 1.0/1.1 | 应仅 TLSv1.2/TLSv1.3 | 弱协议，存在降级攻击风险 |
| Ssl_cipher 为 RC4/DES/EXPORT 等 | 应使用 AES-GCM/ChaCha20 等 | 弱套件，需禁用 |
| have_ssl = NO | 应 YES | 传输明文 |

## 异常处理
- 查询失败捕获异常，提示检查实例连接与 SSL 状态，不向上抛出原始堆栈

## 输出格式
- 结构化输出：TLS 版本配置 + 当前连接版本/套件 + 证书有效期核查命令与预警 + 算法强度评估结论
