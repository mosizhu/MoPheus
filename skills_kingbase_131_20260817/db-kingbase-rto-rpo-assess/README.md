# db-kingbase-rto-rpo-assess

## 能力简介

Kingbase RTO/RPO量化评估技能。核心能力：评估RTO（恢复时间目标：故障检测+切换+验证）与RPO（数据丢失：复制延迟+备份频率），产出差距分析与SLA校验结论。

## 适用场景

- 评估数据库高可用/容灾架构的RTO/RPO是否达标
- 输出量化差距分析与SLA校验结论
- 容灾架构评估与选型
- 容灾演练后评估
- 高可用架构评审

## 触发话术

- "帮我处理一下与 rto-rpo-assess 相关的问题"
- "分析/输出 rto-rpo-assess 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-rto-rpo-assess",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不执行切换操作
- 不修改架构
- 不实际演练
- 不修改复制参数
- 仅做量化评估与SLA校验
- 评估结果作为参考，实际RTO/RPO需通过演练验证

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
