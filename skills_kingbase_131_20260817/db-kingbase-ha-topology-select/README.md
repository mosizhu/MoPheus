# db-kingbase-ha-topology-select

## 能力简介

Kingbase高可用拓扑选型顾问技能。对比流复制/Patroni/repmgr/读写分离方案的RTO/RPO、复杂度与运维成本，输出选型建议与适用边界。

## 适用场景

- 规划高可用架构、在流复制/Patroni/repmgr间做技术选型决策；评估现有HA方案合理性；高可用架构演进规划

## 触发话术

- "规划高可用架构、在流复制/Patroni/repmgr间做技术选型决策"
- "评估现有HA方案合理性"
- "高可用架构演进规划"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-ha-topology-select",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 本技能为只读顾问，不部署或切换任何HA组件；不执行故障转移与配置变更；仅产出选型决策与对比分析

## 禁用场景

- 本技能为只读顾问，不部署或切换任何HA组件；不执行故障转移与配置变更；仅产出选型决策与对比分析

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
