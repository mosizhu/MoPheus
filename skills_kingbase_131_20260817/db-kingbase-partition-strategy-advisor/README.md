# db-kingbase-partition-strategy-advisor

## 能力简介

在建表前设计 Kingbase 分区方案：选择 RANGE/LIST/HASH 分区类型与分区键、确定粒度、预测数据倾斜、评估分区裁剪与本地/全局索引，并规划未来 3 年扩容与冷热分离。属设计期咨询，实际建分区/ATTACH/DETACH 由 partition-manage 执行。

## 适用场景

- 大表分区设计评审
- 分区键与粒度选型
- 数据倾斜 / 分区裁剪失效诊断
- 容量规划与冷热分离（归档）设计

## 触发话术

- "这张大表该怎么分区？"
- "按时间还是按租户分区更好？"
- "分区键怎么选才不会数据倾斜？"
- "分区表索引建本地还是全局？"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |

## 输出示例

```json
{
  "skill": "db-kingbase-partition-strategy-advisor",
  "safe": true,
  "result": {
    "table": "orders",
    "strategy": "RANGE(order_date) 按月",
    "partition_key": "order_date",
    "granularity": "monthly",
    "default_partition": true,
    "index": "本地索引 + PK 含分区键"
  }
}
```

## 安全边界

- 仅输出分区策略设计与诊断结论，不连接数据库执行 DDL
- 不建分区、不 ATTACH/DETACH、不改表结构、不迁移数据、不重建索引

## 禁用场景

- 不执行 CREATE/ATTACH/DETACH PARTITION
- 不执行数据归档与导出
- 不重建/创建索引
- 不处置 DROP 分区（见 partition-manage）

## 版本记录

- v1.0.0 (2026-08-17) 初始版本
