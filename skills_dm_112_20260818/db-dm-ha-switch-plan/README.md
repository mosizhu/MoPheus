# db-dm-ha-switch-plan

## 能力简介
达梦主备切换预案技能。核心能力：计划内switchover与故障failover预案，包含切换前检查（同步状态、数据一致性）、切换步骤（dmwatcher switch）、应用重连、回滚方案。适用场景：计划维护切换、故障应急切换、容灾演练。禁用场景：不实际执行切换操作、不修改集群配置、仅输出切换预案与步骤。

## 适用场景
计划维护切换、故障应急切换、容灾演练。

## 触发话术
- 「请对达梦实例执行达梦主备切换预案技能。核心能力：计划内switchover与」
- 「帮我做达梦主备切换预案技能。核心能力：计划内switchover与，实例地址 host:port」
- 「db-dm-ha-switch-plan：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-ha-switch-plan",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不实际执行切换操作、不修改集群配置、仅输出切换预案与步骤。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
