# db-dm-perf-deepdive

## 能力简介
达梦性能深度分析技能（只读）。核心能力：V$SYSTEM_EVENT等待事件统计、V$SQLSTATS TOP SQL分析、Buffer命中率深度分析、V$SYSSTAT系统统计、锁竞争与争用分析、会话级性能采样。适用场景：性能瓶颈定位、等待事件分析、TOP SQL优化。禁用场景：不修改任何参数、不创建索引、不终止会话，仅只读采集与分析。

## 适用场景
性能瓶颈定位、等待事件分析、TOP SQL优化。

## 触发话术
- 「请对达梦实例执行达梦性能深度分析技能（只读）。核心能力：V$SYSTEM_E」
- 「帮我做达梦性能深度分析技能（只读）。核心能力：V$SYSTEM_E，实例地址 host:port」
- 「db-dm-perf-deepdive：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-perf-deepdive",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不修改任何参数、不创建索引、不终止会话，仅只读采集与分析。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-ops）
