# db-kingbase-slow-log-switch 使用说明

## 能力简介
运行时开启/关闭慢查询日志采集（调整 log_min_duration_statement 等运行时参数），自动记录原值并生成回滚语句。不触碰日志文件路径与文件清理。

## 适用场景
- 临时开启慢查询采集排查性能问题
- 排查完成后关闭以降低 IO 开销
- 配合慢查询分析（slow-query-find）采集样本

## 触发话术
- “临时开启慢查询日志，阈值 1 秒”
- “把慢查询日志关掉”
- “帮我采集一段时间的慢 SQL”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| action | string | 是 | on | on(开启) / off(关闭) |
| threshold_ms | integer | 否 | 1000 | 开启时的慢查询阈值（毫秒） |

## 输出示例
```json
{
  "skill": "db-kingbase-slow-log-switch",
  "action": "on",
  "threshold_ms": 1000,
  "old_value": "-1",
  "rollback": "ALTER SYSTEM SET log_min_duration_statement = '-1';",
  "safe": true
}
```

## 安全边界
- 不修改日志文件路径（log_directory 等）。
- 不清理、不删除日志文件。
- 不修改非日志类参数。
- 变更留痕，回滚语句随结果返回，建议排查后及时关闭。

## 禁用场景
- 不修改日志文件路径
- 不清理或删除日志文件
- 不修改非日志类参数
- 不执行实例重启

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
