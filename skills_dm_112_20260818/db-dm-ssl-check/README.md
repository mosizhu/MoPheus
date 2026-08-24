# db-dm-ssl-check

## 能力简介
达梦SSL/TLS传输加密配置检查技能。核心能力：检查SSL配置（ENABLE_SSL、SSL_CERT_PATH）、证书状态、连接加密状态、客户端SSL强制。适用场景：传输加密合规检查、强制SSL连接、等保/GDPR传输加密项预检。禁用场景：不替换/重新生成证书文件、不修改SSL配置。

## 适用场景
传输加密合规检查、强制SSL连接、等保/GDPR传输加密项预检。

## 触发话术
- 「请对达梦实例执行达梦SSL/TLS传输加密配置检查技能。核心能力：检查SSL」
- 「帮我做达梦SSL/TLS传输加密配置检查技能。核心能力：检查SSL，实例地址 host:port」
- 「db-dm-ssl-check：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-ssl-check",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不替换/重新生成证书文件、不修改SSL配置。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
