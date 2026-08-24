---
name: "db-mysql-er-model-design"
description: "MySQL业务数据建模技能。核心能力：从业务需求出发完成概念模型、逻辑模型、物理模型三级建模，识别核心实体与实体间关系（1:1/1:N/N:N），输出ER图描述、关系模式与建表DDL草案。适用场景：新业务系统上线前的表结构设计、业务需求转数据模型、数据库Schema评审准备、概念模型到物理模型落地。禁用场景：本技能仅产出模型与DDL草案，不直接连接数据库执行建表等写操作；不执行任何数据变更、表结构变更或破坏性操作；涉及分库分表时仅给出逻辑分片建议，落地分片方案交由分库分表专项技能负责。"
version: "v1.0.0"
tags: db-query
params:
  - name: "business_desc"
    type: "string"
    required: true
    default: ""
    desc: "业务需求描述，含业务流程、数据流向、数据量预估"
  - name: "entities"
    type: "string"
    required: true
    default: ""
    desc: "核心实体清单，含实体名及关键属性（逗号或换行分隔）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 业务数据建模（ER 设计）

从业务需求完成概念模型、逻辑模型、物理模型三级建模，输出 ER 图描述、关系模式与建表 DDL 草案。轻量化、通用化、不依赖其他 Skill，仅产出设计与 DDL 草案，不直接连接数据库执行任何写操作。

## 核心能力
- 单一职责：业务需求 → 概念/逻辑/物理模型 → ER 图 + 关系模式 + 建表 DDL 草案。

## 适用场景
- 新业务系统上线前的表结构设计；
- 业务需求转数据模型、评审 Schema 设计；
- 概念模型到物理模型的落地。

## 禁用场景 / 安全边界
- 不连接数据库执行建表/改表等写操作；
- 不执行任何数据变更、表结构变更或破坏性操作；
- 分库分表仅给逻辑分片建议，落地方案交由分库分表专项技能；
- 仅按需手动触发，不自动执行。

## 执行逻辑（轻量化三步）

### 1. 概念模型（识别实体与关系）
- 从 `business_desc` 抽取核心实体，结合 `entities` 清单补全属性；
- 识别实体间关系基数：1:1、1:N、N:N；
- 输出实体清单与关系描述（文字版 ER 图）。

### 2. 逻辑模型（关系模式 + 范式）
- 将 ER 转化为关系模式：实体→表，属性→列，关系→外键或关联表（N:N 必须拆中间表）；
- 以第三范式（3NF）为基准，仅在明确读写热点时记录反范式冗余字段及一致性维护方式；
- 标注主键候选、唯一约束、非空约束、枚举域。

### 3. 物理模型（DDL 草案）
- 字段类型选型：整数（TINYINT/INT/BIGINT）、定长 CHAR vs 变长 VARCHAR、金额 DECIMAL(p,s)、时间 DATETIME vs TIMESTAMP、半结构化 JSON；
- 主键策略：自增 ID（默认）/ 雪花 ID（分布式）/ 业务主键（自然键），明确选择理由；
- 索引：主键、必要的二级索引、联合索引最左前缀；
- 引擎统一 InnoDB，字符集 utf8mb4，明确注释（COMMENT）。

## 输出格式（结构化、可渲染）

```
=== 一、概念模型（ER 图描述） ===
实体：用户(user)、订单(order)、订单明细(order_item)
关系：user 1—N order；order 1—N order_item；user N—N ...（如适用拆中间表）

=== 二、逻辑模型（关系模式） ===
user(user_id PK, name, ...)
order(order_id PK, user_id FK→user, ...)
order_item(item_id PK, order_id FK→order, ...)

=== 三、物理模型（建表 DDL 草案） ===
CREATE TABLE `user` (
  `user_id`   BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT '用户ID',
  `name`      VARCHAR(64)     NOT NULL DEFAULT '' COMMENT '昵称',
  `created_at` DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  PRIMARY KEY (`user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户表';

=== 四、评审结论 ===
范式级别：3NF；反范式字段：无；主键：自增BIGINT；预估单表3年量级：xxx。
```

## 异常处理
- 缺少 `business_desc` 或 `entities`：返回 `{status:error, code:PARAM_MISSING, message:"请补充业务需求描述与核心实体清单"}`，不臆造实体。
- 实体关系冲突（如 N:N 未拆表）：提示并给出拆中间表建议，不擅自执行。
- 捕获异常仅输出结构化错误提示，禁止泄露原始报错栈。
