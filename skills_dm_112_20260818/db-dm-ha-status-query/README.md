# db-dm-ha-status-query

## 能力简介
达梦数据守护集群状态查询技能。核心能力：查询V$DMWATCHER、V$DMMAL_INFO、V$INSTANCE（mode/status），获取主备角色、守护进程状态、MAL链路状态、同步模式、集群健康度。适用场景：高可用集群巡检、主备状态确认、MAL链路排查、故障排查前置。禁用场景：不执行故障转移、不修改集群配置。

## 适用场景
高可用集群巡检、主备状态确认、MAL链路排查、故障排查前置。

## 触发话术
- 「请对达梦实例执行达梦数据守护集群状态查询技能。核心能力：查询V$DMWATC」
- 「帮我做达梦数据守护集群状态查询技能。核心能力：查询V$DMWATC，实例地址 host:port」
- 「db-dm-ha-status-query：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-ha-status-query",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不执行故障转移、不修改集群配置。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
