# MySQL 业务数据建模（ER 设计）说明文档

## 能力简介
从业务需求出发完成概念模型、逻辑模型、物理模型三级建模，识别核心实体与实体间关系（1:1 / 1:N / N:N），输出 ER 图描述、关系模式与建表 DDL 草案。仅产出设计与 DDL 草案，不直接连接数据库执行写操作。

## 适用场景
- 新业务系统上线前的表结构设计；
- 业务需求转数据模型、数据库 Schema 评审准备；
- 概念模型到物理模型的落地。

## 触发话术
- "帮我根据业务需求设计订单系统的表结构"
- "把这个业务流程建模成 ER 图和建表 DDL"
- "新业务要上线，先出一套数据模型草案"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| business_desc | string | 是 | | 业务需求描述，含业务流程、数据流向、数据量预估 |
| entities | string | 是 | | 核心实体清单，含实体名及关键属性（逗号或换行分隔） |

## 输出示例
```
=== 一、概念模型（ER 图描述） ===
实体：用户(user)、订单(order)、订单明细(order_item)
关系：user 1—N order；order 1—N order_item

=== 二、逻辑模型（关系模式） ===
user(user_id PK, name, created_at)
order(order_id PK, user_id FK→user, amount, created_at)
order_item(item_id PK, order_id FK→order, sku, qty)

=== 三、物理模型（建表 DDL 草案） ===
CREATE TABLE `user` (
  `user_id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT '用户ID',
  `name` VARCHAR(64) NOT NULL DEFAULT '' COMMENT '昵称',
  PRIMARY KEY (`user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户表';
...（order / order_item 略）

=== 四、评审结论 ===
范式级别：3NF；反范式字段：无；主键：自增BIGINT。
```

## 安全边界
- 安全等级 query：仅产出模型与 DDL 草案，不连接数据库、不执行任何写操作；
- 所有设计可追溯、可评审，不涉及数据变更。

## 禁用场景
- 不连接数据库执行建表/改表等写操作；
- 不执行任何数据变更、表结构变更或破坏性操作；
- 分库分表仅给逻辑分片建议，落地方案交由分库分表专项技能。

## 版本记录
- v1.0.0（2026-07-24）：初始化出厂预置技能。
