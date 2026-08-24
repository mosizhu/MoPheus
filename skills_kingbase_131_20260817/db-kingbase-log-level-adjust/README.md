# db-kingbase-log-level-adjust 使用说明

## 能力简介
运行时动态调整日志采集参数（log_min_messages / log_min_duration_statement / log_statement 等），自动记录原值并生成回滚语句。不触碰日志文件路径与文件清理。

## 适用场景
- 临时提升日志详细度排查问题
- 慢查询阈值临时调整（log_min_duration_statement）
- 排查后及时还原日志级别

## 触发话术
- “临时把慢查询日志阈值调到 1 秒”
- “把日志级别调详细点排查问题”
- “排查完帮我把日志级别还原”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| param_name | string | 是 | 无 | 日志参数名（log_* 前缀） |
| param_value | string | 是 | 无 | 目标参数值 |

## 输出示例
```json
{
  "skill": "db-kingbase-log-level-adjust",
  "param": "log_min_duration_statement",
  "old_value": "-1",
  "new_value": "1000",
  "rollback": "ALTER SYSTEM SET log_min_duration_statement = '-1';",
  "safe": true
}
```

## 安全边界
- 不修改日志文件路径（log_directory/log_destination 等文件级配置谨慎处理，仅允许运行态可改项）。
- 不清理、不删除日志文件。
- 不修改非日志类参数。
- 变更留痕，回滚语句随结果返回，建议排查后及时还原。

## 禁用场景
- 不修改日志文件路径（log_directory 等文件级配置）
- 不清理或删除日志文件
- 不修改非日志类参数
- 不执行实例重启

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
