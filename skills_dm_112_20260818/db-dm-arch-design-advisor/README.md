# db-dm-arch-design-advisor

## 能力简介
达梦集群架构设计与技术选型顾问技能。依据业务规模、SLA等级、预估QPS，给出架构设计（数据守护/DSC集群/单实例）与技术选型建议，包含数据守护 vs DSC对比、主备同步模式（MAL/SYNC/ASYNC/TIMELY）、Oracle兼容性评估、RPO/RTO分析。

## 适用场景
达梦集群架构设计与技术选型顾问技能。依据业务规模、SLA等级、预估QPS，给出架构设计（数据守护/DSC集群/单实例）与技术选型建议，包含数据守护 vs DSC对比、主备同步模式（MAL/SYNC/ASYNC/TIMELY）、Oracle兼容性评估、RPO/RTO分析。

## 触发话术
- 「请对达梦实例执行达梦集群架构设计与技术选型顾问技能。依据业务规模、SLA等级」
- 「帮我做达梦集群架构设计与技术选型顾问技能。依据业务规模、SLA等级，实例地址 host:port」
- 「db-dm-arch-design-advisor：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址 |

## 输出示例
```json
{
  "skill": "db-dm-arch-design-advisor",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
只读查询类技能：仅采集与展示，不执行任何写操作、不修改配置、不破坏业务数据。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-ops）
