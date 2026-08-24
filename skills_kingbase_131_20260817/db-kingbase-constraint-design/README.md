# db-kingbase-constraint-design

## 能力简介

为 Kingbase 表的主键、外键、CHECK、唯一、NOT NULL 约束提供最优设计方案，涵盖分区表主键须含分区键、外键引用完整性、CHECK 域完整性、约束命名规范与 NOT VALID 加约束的在线策略，并点明与 Oracle/PostgreSQL 差异。

## 适用场景

- 新建表约束设计与评审
- 存量表缺失/冗余约束审查
- 数据质量与引用完整性加固
- 大表在线加约束（避免长锁）

## 触发话术

- "这张表该怎么设计主键和外键？"
- "分区表的主键有什么特殊要求？"
- "帮我审查表的约束是否完整"
- "大表加外键怎么避免锁表？"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |

## 输出示例

```json
{
  "skill": "db-kingbase-constraint-design",
  "safe": true,
  "result": {
    "table": "orders_pt",
    "primary_key": "PK 必须包含分区键 order_date",
    "foreign_keys": ["fk_order_item_order -> orders(order_id)"],
    "checks": ["ck_product_price: price > 0"]
  }
}
```

## 安全边界

- 仅输出约束设计方案与审查结论，不连接数据库执行 DDL
- 不修改表结构、不加/删约束、不禁用系统约束、不重建索引

## 禁用场景

- 不执行 ALTER TABLE ADD/DROP CONSTRAINT
- 不禁用/启用系统约束
- 不重建唯一索引
- 不改动外键级联行为

## 版本记录

- v1.0.0 (2026-08-17) 初始版本
