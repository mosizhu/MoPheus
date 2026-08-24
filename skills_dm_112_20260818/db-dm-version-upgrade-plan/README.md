# db-dm-version-upgrade-plan

## 能力简介
达梦版本升级与迁移策略顾问技能。覆盖DM7→DM8升级评估、Oracle兼容性检查、数据迁移方案、回滚预案，产出升级评估报告与执行runbook。

## 适用场景
达梦版本升级与迁移策略顾问技能。覆盖DM7→DM8升级评估、Oracle兼容性检查、数据迁移方案、回滚预案，产出升级评估报告与执行runbook。

## 触发话术
- 「请对达梦实例执行达梦版本升级与迁移策略顾问技能。覆盖DM7→DM8升级评估、」
- 「帮我做达梦版本升级与迁移策略顾问技能。覆盖DM7→DM8升级评估、，实例地址 host:port」
- 「db-dm-version-upgrade-plan：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址 |

## 输出示例
```json
{
  "skill": "db-dm-version-upgrade-plan",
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
