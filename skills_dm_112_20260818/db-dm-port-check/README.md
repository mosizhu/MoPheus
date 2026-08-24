# db-dm-port-check

## 能力简介
达梦端口开放与连接来源校验技能。核心能力：查询V$INSTANCE、dm.ini配置（PORT_NUM）、监听端口、连接来源IP分布（V$SESSIONS）、远程访问配置。适用场景：端口安全检查、连接来源审计、防火墙策略验证、异常IP检测。禁用场景：不修改防火墙规则、不关闭端口、不阻断连接。

## 适用场景
端口安全检查、连接来源审计、防火墙策略验证、异常IP检测。

## 触发话术
- 「请对达梦实例执行达梦端口开放与连接来源校验技能。核心能力：查询V$INSTA」
- 「帮我做达梦端口开放与连接来源校验技能。核心能力：查询V$INSTA，实例地址 host:port」
- 「db-dm-port-check：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-port-check",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不修改防火墙规则、不关闭端口、不阻断连接。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
