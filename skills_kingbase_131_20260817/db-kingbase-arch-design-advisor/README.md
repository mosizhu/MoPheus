# db-kingbase-arch-design-advisor

## 能力简介

Kingbase集群架构设计与技术选型顾问技能。依据业务规模、SLA等级、预估QPS与数据量，给出架构设计（流复制主备/repmgr/Patroni兼容）与技术选型建议。包含repmgr vs Patroni对比、同步模式选择、RPO/RTO分析。注意Kingbase使用sys_前缀系统视图。

## 适用场景
- 新业务上线架构规划
- 现有架构扩容演进评估
- 高可用方案技术选型评审（repmgr vs Patroni）
- 容灾架构RPO/RTO SLA评估
- 读分离与读扩展架构规划

## 触发话术

- "帮我处理一下与 arch-design-advisor 相关的问题"
- "分析/输出 arch-design-advisor 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-arch-design-advisor",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 本技能为只读顾问，不直接部署或执行任何实例搭建
- 不执行配置变更与数据迁移
- 仅产出架构方案、拓扑与选型建议
- Kingbase使用sys_前缀系统视图，与PostgreSQL的pg_前缀区分
- 不涉及具体SQL调优

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
