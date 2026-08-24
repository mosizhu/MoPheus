# db-kingbase-connection-pool-optimize

## 能力简介

Kingbase连接池优化建议技能。分析连接数使用、空闲连接、连接来源，给出连接池大小建议与保活策略。

## 适用场景

- 连接数过高或频繁耗尽；空闲连接过多导致资源浪费；连接池大小规划

## 触发话术

- "连接数过高或频繁耗尽"
- "空闲连接过多导致资源浪费"
- "连接池大小规划"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-connection-pool-optimize",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 不修改连接参数；不执行KILL连接操作；仅分析与建议

## 禁用场景

- 不修改连接参数；不执行KILL连接操作；仅分析与建议

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
