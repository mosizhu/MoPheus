# db-dm-archive-manage

## 能力简介
达梦归档日志管理技能。核心能力：查询V$ARCHIVED_LOG、V$ARCHIVE_DEST、V$RLOG，监控归档日志生成速率、归档空间使用、保留策略、归档间隙。包含清理策略。适用场景：归档空间治理、归档策略调整、归档间隙排查、归档保留周期管理。禁用场景：不直接执行归档日志删除（需DBA评估）、不修改归档配置。

## 适用场景
归档空间治理、归档策略调整、归档间隙排查、归档保留周期管理。

## 触发话术
- 「请对达梦实例执行达梦归档日志管理技能。核心能力：查询V$ARCHIVED_L」
- 「帮我做达梦归档日志管理技能。核心能力：查询V$ARCHIVED_L，实例地址 host:port」
- 「db-dm-archive-manage：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-archive-manage",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不直接执行归档日志删除（需DBA评估）、不修改归档配置。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
