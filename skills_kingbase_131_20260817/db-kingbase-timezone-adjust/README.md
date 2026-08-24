# db-kingbase-timezone-adjust 使用说明

## 能力简介
调整数据库或会话时区（timezone 参数），库级走 ALTER DATABASE、会话级走 SET，自动记录原值并生成回滚语句。仅改时区参数，不触碰 OS 时区与历史数据。

## 适用场景
- 业务时区统一与标准化对齐
- 多地域部署时区调整
- 时区相关排查（如时间戳解释偏差）

## 触发话术
- “把 appdb 的时区改成 Asia/Shanghai”
- “这个会话时区调到 UTC”
- “帮我把数据库时区统一一下”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| timezone | string | 是 | 无 | 目标时区（如 Asia/Shanghai / UTC+8） |
| scope | string | 否 | database | database(库级) / session(会话级) |

## 输出示例
```json
{
  "skill": "db-kingbase-timezone-adjust",
  "scope": "database",
  "old_value": "UTC",
  "new_value": "Asia/Shanghai",
  "rollback": "ALTER DATABASE appdb SET timezone = 'UTC';",
  "safe": true
}
```

## 安全边界
- 不修改操作系统时区。
- 不修改需重启生效的核心参数。
- 不批量改写历史数据时间戳（时区调整仅影响后续时间戳解释）。
- 变更留痕，回滚语句随结果返回。

## 禁用场景
- 不修改操作系统时区
- 不修改需重启生效的核心参数
- 不批量改写历史数据时间戳
- 不执行实例重启

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
