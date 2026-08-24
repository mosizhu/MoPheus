# db-kingbase-ssl-config-manage
## 能力简介
轻量管理 KingbaseES 传输层 SSL 加密配置（开关/证书/CA/套件/强制加密），保障客户端-服务端链路保密性与完整性，满足等保"数据保密性/完整性"与国密合规。配置可回滚、支持热重载。

## 适用场景
- 等保三级传输加密（数据保密性/完整性）。
- 公网、跨机房、混合云链路加密。
- 强制拒绝明文连接（require_secure_transport）。
- 国密 SM2/SM3/SM4 合规改造。

## 触发话术
- "开启数据库 SSL 传输加密"
- "强制所有连接走加密"
- "配置服务端证书和密钥"
- "看看 SSL 现在开没开"
- "国密套件怎么配"

## 入参说明
- instance_host（可选）：目标实例主机。
- db_name（可选）：目标数据库名。
- port（可选）：端口，默认 54321。
- require_secure（可选）：是否强制加密传输 on/off，默认 off。
- cert_path（可选）：服务端证书/密钥文件路径。

## 输出示例
```
ssl                   = on
ssl_cert_file        = server.crt
ssl_key_file         = server.key
require_secure_transport = on
已 sys_reload_conf() 生效；sys_stat_ssl 显示连接 ssl=true。
```

## 安全边界
仅配置 SSL GUC 参数；不签发/轮换证书文件、不调 sys_hba 接入规则、不调三权分立；证书文件权限须 0600 且属运行 OS 用户。

## 禁用场景
- 不签发证书、不修改三权分立开关、不改 hba 规则、不动 OS 防火墙。
- 回滚方式：变更前 SHOW 导出原 ssl 参数，并保持 ssl=off 可用配置副本；出错时设回原值并 sys_reload_conf()；开启强制加密前确认应用驱动均支持 SSL。

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
