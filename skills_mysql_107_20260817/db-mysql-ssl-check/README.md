# MySQL SSL/TLS 传输加密检查与整改 说明文档

## 能力简介
本技能检查 MySQL SSL/TLS 传输加密配置（证书状态、SSL 能力、用户 REQUIRE 约束、require_secure_transport），并按需执行轻量、可逆的传输加密强制整改。证书文件替换/重生成属 OS 级高危操作，本技能仅检查与建议。

## 适用场景
- 传输加密合规检查
- 强制 SSL 连接、为账号设置 REQUIRE SSL/X509
- 等保2.0 / GDPR 传输加密项整改

## 触发话术
- "检查一下MySQL的SSL配置和证书状态"
- "把app_user账号改成必须SSL连接"
- "开启全局强制安全传输"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 MySQL 实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL 实例端口 |

## 输出示例
```
### SSL/TLS 检查报告
- have_ssl: YES
- 证书: ssl_cert=/var/lib/mysql/server-cert.pem（存在）
- require_secure_transport: OFF
- 需整改账号: app_user@10.% 无SSL要求
### 整改（可回滚）
ALTER USER 'app_user'@'10.%' REQUIRE SSL;
-- 回滚: ALTER USER 'app_user'@'10.%' REQUIRE NONE;
```

## 安全边界
- 本技能安全等级为 modify，变更仅限 ALTER USER REQUIRE 与 SET PERSIST require_secure_transport。
- 所有变更可回滚，开启前确认证书与驱动就绪。
- 所有操作可追溯、可审计。

## 禁用场景
- 不替换/重新生成服务器证书文件（OS 级高危，仅检查与建议）。
- 不调用其他 Skill。
- 不执行与传输加密无关的配置变更。

## 版本记录
- v1.0.0（2026-07-24）：新建。SSL/TLS 检查与轻量可逆整改单一职责技能，safe_level=modify，tags=db-security。
