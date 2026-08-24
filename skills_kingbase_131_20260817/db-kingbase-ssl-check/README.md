# db-kingbase-ssl-check

## 能力简介

Kingbase SSL/TLS传输加密配置检查技能。核心能力：检查ssl/ssl_cert_file/ssl_key_file/ssl_ca_file配置、sys_stat_ssl连接加密状态、证书有效性、客户端SSL强制策略。

## 适用场景

- 传输加密合规检查（等保2.0/GDPR/PIPL传输加密项预检）
- 证书即将过期或已过期的发现
- 强制 SSL 连接评估
- 未加密远程连接发现
- 定期 SSL 安全审计

## 触发话术

- "帮我处理一下与 ssl-check 相关的问题"
- "分析/输出 ssl-check 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-ssl-check",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不替换或重新生成服务器证书文件（属OS级高危操作，仅检查与建议）
- 不修改 SSL 配置参数（ssl/ssl_cert_file/ssl_key_file等）
- 不修改 sys_hba.conf 认证配置
- 不修改最小 TLS 协议版本或密码套件
- 不重启实例使 SSL 配置生效
- 仅产出检查结果与整改建议

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
