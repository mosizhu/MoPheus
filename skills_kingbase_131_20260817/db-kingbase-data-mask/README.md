# db-kingbase-data-mask

## 能力简介

Kingbase敏感数据识别与脱敏方案技能。识别PII/PCI/PHI类敏感字段，给出动态脱敏（视图重写）与静态脱敏导出建议。

## 适用场景

- 敏感数据资产梳理；数据脱敏方案设计；GDPR/PIPL去标识化与删除权合规预检

## 触发话术

- "敏感数据资产梳理"
- "数据脱敏方案设计"
- "GDPR/PIPL去标识化与删除权合规预检"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-data-mask",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 不执行实际脱敏写操作；不执行DELETE删除数据；仅识别与产出方案/脚本建议

## 禁用场景

- 不执行实际脱敏写操作；不执行DELETE删除数据；仅识别与产出方案/脚本建议

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
