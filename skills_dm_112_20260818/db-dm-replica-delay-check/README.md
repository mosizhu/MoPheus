# db-dm-replica-delay-check

## 能力简介
达梦主备同步延迟专项检查技能。核心能力：查询V$RLOG、V$DMMAL_INFO、归档日志状态，分析LSN差距、同步延迟、归档状态、备库应用进度。适用场景：复制延迟排查、延迟根因定位、LSN一致性检查、主备同步诊断。禁用场景：不执行主从切换、不修改复制参数。

## 适用场景
复制延迟排查、延迟根因定位、LSN一致性检查、主备同步诊断。

## 触发话术
- 「请对达梦实例执行达梦主备同步延迟专项检查技能。核心能力：查询V$RLOG、V」
- 「帮我做达梦主备同步延迟专项检查技能。核心能力：查询V$RLOG、V，实例地址 host:port」
- 「db-dm-replica-delay-check：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-replica-delay-check",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不执行主从切换、不修改复制参数。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
