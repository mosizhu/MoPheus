---
name: db-kingbase-ssl-config-manage
description: "管理 Kingbase 传输层 SSL 加密配置（开关/证书/强制加密），保障通信保密性。适用场景：等保"数据保密性/完整性"传输加密、公网/跨机房链路加密、国密合规。禁用场景：不签发/轮换证书文件本身、不修改 sys_hba 接入规则、不调整三权分立。"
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
  - name: require_secure
    type: string
    description: "是否强制加密传输 on/off，默认 off"
    required: false
  - name: cert_path
    type: string
    description: "服务端证书/密钥文件路径"
    required: false
support_db: kingbase
safe_level: modify
author: "出厂预置"
update_time: 2026-08-17
---

# 核心能力
对 KingbaseES 传输层 SSL 加密进行轻量、可回滚的配置管理，覆盖开关、服务端证书/密钥、CA、加密套件与"强制加密传输"，保障客户端-服务端链路保密性与完整性，满足等保"数据保密性/完整性"与国密合规要求。

# 操作步骤
## 1. 现状核查
```sql
SHOW ssl;
SHOW ssl_cert_file;
SHOW ssl_key_file;
SHOW ssl_ca_file;
SHOW ssl_ciphers;
SHOW require_secure_transport;
```
> 变更前导出上述参数作为回滚备份。

## 2. 启用 SSL（需证书/密钥已部署在 data 目录）
```sql
ALTER SYSTEM SET ssl = on;
ALTER SYSTEM SET ssl_cert_file = 'server.crt';
ALTER SYSTEM SET ssl_key_file  = 'server.key';
ALTER SYSTEM SET ssl_ca_file   = 'root.crt';   -- 双向认证时配置
-- 国密版可指定 SM 套件：ALTER SYSTEM SET ssl_ciphers = 'SM2-SM4-SM3:...';
SELECT sys_reload_conf();
-- 验证
SHOW ssl;   -- 期望 on
```

## 3. 强制加密传输（禁止明文连接）
```sql
ALTER SYSTEM SET require_secure_transport = on;
SELECT sys_reload_conf();
-- 验证现有连接加密状态
SELECT pid, usename, ssl, version FROM sys_stat_ssl WHERE ssl;
```

## 4. 关闭/回退
```sql
ALTER SYSTEM SET ssl = off;
ALTER SYSTEM SET require_secure_transport = off;
SELECT sys_reload_conf();
```

# 三权分立与权限要点
- SSL 配置属 `sys_kingbase.conf` GUC 参数，`ALTER SYSTEM SET` 由具备配置文件写权限的账号（通常 SYSDBA/运行账号）执行；证书文件权限须为 0600 且属运行 OS 用户，否则实例启动失败。
- 该配置不依赖三权分立开关，但安全策略一致性由 SYSSSO 协同把关。

# 与 Oracle / PostgreSQL 差异
- **vs PostgreSQL**：参数名完全一致（`ssl`/`ssl_cert_file`/`ssl_key_file`/`ssl_ciphers`），视图 `sys_stat_ssl`（PG 为 `pg_stat_ssl`）；Kingbase 国密版额外支持 SM2/SM3/SM4 套件。
- **vs Oracle**：Oracle 用 `sqlnet.ora` 的 `SQLNET.ENCRYPTION_SERVER=REQUIRED` + `SQLNET.CRYPTO_CHECKSUM_SERVER` 及钱包（Wallet）管理；Kingbase 采用 OpenSSL 体系参数，配置更扁平、可热重载。

# 安全边界与回滚
- 本技能只配置 SSL 参数，**不**签发/轮换证书文件、不调 sys_hba、不调三权分立。
- 回滚方式：变更前 `SHOW` 导出原 ssl 参数并保持 `ssl=off` 的可用配置副本；出错时将 `ssl`/`require_secure_transport` 设回原值并 `sys_reload_conf()`。
- 启用 `require_secure_transport=on` 前须确认所有应用驱动已支持 SSL，避免明文连接被整体拒连导致业务中断；证书到期需提前轮换。
