# db-dm-replica-status-panorama

## 能力简介
达梦复制状态全景查看技能（只读）。核心能力：全景呈现V$RLOG同步状态、V$DMMAL_INFO链路状态、归档状态、主备角色快照，输出主备复制状态全量视图。适用场景：复制健康度巡检、故障排查前置、切换前状态确认。禁用场景：不修改复制配置、不执行切换、不调整参数。

## 适用场景
复制健康度巡检、故障排查前置、切换前状态确认。

## 触发话术
- 「请对达梦实例执行达梦复制状态全景查看技能（只读）。核心能力：全景呈现V$RL」
- 「帮我做达梦复制状态全景查看技能（只读）。核心能力：全景呈现V$RL，实例地址 host:port」
- 「db-dm-replica-status-panorama：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-replica-status-panorama",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不修改复制配置、不执行切换、不调整参数。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-ops）
