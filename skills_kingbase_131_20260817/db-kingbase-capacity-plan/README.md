# db-kingbase-capacity-plan

## 能力简介

Kingbase容量规划与资源评估顾问技能。基于预估QPS、数据量、shared_buffers需求与增长年限（3-5年），建立CPU/内存/磁盘/网络资源模型，输出容量规划与分阶段扩容里程碑。包含shared_buffers计算、WAL空间估算、连接数规划。

## 适用场景
- 新业务容量评估
- 资源预算申报
- 扩容规划
- 性能瓶颈预判
- 数据增长趋势分析

## 触发话术

- "帮我处理一下与 capacity-plan 相关的问题"
- "分析/输出 capacity-plan 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-capacity-plan",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 本技能为只读顾问，不执行任何资源调整
- 不执行实例规格变更或数据重分布
- 仅产出容量模型、资源清单与扩容里程碑
- Kingbase使用sys_前缀系统视图
- 预估值基于经验公式，实际需结合压测验证

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
