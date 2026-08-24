# db-kingbase-perf-deepdive

## 能力简介

Kingbase性能深度分析技能。通过sys_stat_statements、等待事件、Buffer Cache、锁争用、WAL等多维度深度性能分析，定位性能瓶颈根因。

## 适用场景

- 性能瓶颈深度定位；慢查询根因分析；系统级性能调优前置分析

## 触发话术

- "性能瓶颈深度定位"
- "慢查询根因分析"
- "系统级性能调优前置分析"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-perf-deepdive",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 不修改任何配置参数；不终止会话；不触发告警

## 禁用场景

- 不修改任何配置参数；不终止会话；不触发告警

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
