---
name: db-kingbase-constraint-design
description: "约束设计建议：为主键、外键、CHECK、唯一、NOT NULL 给出 Kingbase 最优约束方案（含分区表主键须含分区键、外键引用完整性、命名规范、启用/校验策略）。适用场景：新建表约束设计、存量表缺失/冗余约束审查、数据质量与引用完整性加固。禁用场景：不执行 ALTER TABLE 加/删约束、不改表结构、不禁用系统约束、不重建索引。"
version: v1.0.0
tags:
  - "db-query"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
support_db: kingbase
safe_level: query
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 约束设计建议

## 一、约束全景与设计目标

```
数据质量 = 实体完整(PK) + 引用完整(FK) + 域完整(CHECK/NOT NULL) + 业务唯一(UK)
   │              │              │                    │
 行唯一标识     父子关系不悬空   取值范围合法          业务键不重复
```

## 二、主键（PRIMARY KEY）

```sql
-- 单表自增主键（推荐 BIGINT IDENTITY，见 sequence-strategy-advisor）
CREATE TABLE orders (
    order_id   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_no   VARCHAR(32) NOT NULL
);

-- ⚠️ 分区表主键【必须包含分区键】，否则建表报错
CREATE TABLE orders_pt (
    order_id    BIGINT NOT NULL,
    tenant_id   INT    NOT NULL,
    order_date  DATE   NOT NULL,
    PRIMARY KEY (order_id, order_date)   -- order_date 为分区键，须入 PK
) PARTITION BY RANGE (order_date);
```

| 要点 | 建议 |
|------|------|
| 类型 | BIGINT（避免 INTEGER 溢出） |
| 生成 | IDENTITY / SEQUENCE（见 sequence-strategy-advisor） |
| 分区表 | PK 必含分区键 |
| 命名 | pk_<表名> |

## 三、外键（FOREIGN KEY）

```sql
CREATE TABLE order_item (
    item_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id   BIGINT NOT NULL REFERENCES orders(order_id),
    product_id BIGINT NOT NULL REFERENCES product(product_id)
);

-- 显式命名与级联策略（谨慎使用 ON DELETE CASCADE）
ALTER TABLE order_item
    ADD CONSTRAINT fk_order_item_order
    FOREIGN KEY (order_id) REFERENCES orders(order_id)
    ON DELETE RESTRICT ON UPDATE NO ACTION;
```

| 要点 | 建议 |
|------|------|
| 被引用列 | 须为 PK 或具唯一约束 |
| 级联 | 默认 NO ACTION；慎用 CASCADE（易误删） |
| 跨分区 | 分区子表 FK 指向非分区父表可行；分区父表互引需注意 |
| 命名 | fk_<子表>_<父表> |
| 性能 | FK 列须有索引（建 FK 不自动建索引） |

> 注意：Kingbase/Oracle 兼容模式下可写 `REFERENCES`；外键列务必单独建索引以加速级联校验与反向查询。

## 四、CHECK 约束（域完整性）

```sql
CREATE TABLE product (
    product_id   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    price        NUMERIC(10,2) NOT NULL CHECK (price > 0),
    stock        INT NOT NULL DEFAULT 0 CHECK (stock >= 0),
    status       VARCHAR(20) NOT NULL CHECK (status IN ('on','off','del'))
);

-- 跨列 CHECK
CREATE TABLE promotion (
    promo_id   BIGINT PRIMARY KEY,
    start_date DATE NOT NULL,
    end_date   DATE NOT NULL CHECK (end_date >= start_date)
);
```

| 要点 | 建议 |
|------|------|
| 取值枚举 | CHECK IN (...) 或码表 + FK |
| 命名 | ck_<表名>_<列/规则> |
| 表达式 | 可引用同表多列 |
| 分区表 | CHECK 下沉到每个子表自动继承 |

## 五、唯一约束（UNIQUE）

```sql
-- 业务唯一键（如订单号、手机号）
ALTER TABLE orders ADD CONSTRAINT uk_orders_order_no UNIQUE (order_no);
-- 复合唯一（租户内唯一）
ALTER TABLE customer ADD CONSTRAINT uk_cust_tenant_phone UNIQUE (tenant_id, phone);
```

> 唯一约束自动创建唯一索引；多列唯一注意顺序与左前缀查询匹配。

## 六、NOT NULL 与默认值

```sql
created_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
is_deleted   BOOLEAN   NOT NULL DEFAULT FALSE
```

| 要点 | 建议 |
|------|------|
| 核心列 | 必填列一律 NOT NULL |
| 默认 | 用 DEFAULT 而非应用层兜底 |
| 历史空值 | 先 UPDATE 再 ALTER NOT NULL（避免长锁/重写） |

## 七、约束命名与启用策略

| 类型 | 命名前缀 | 说明 |
|------|---------|------|
| PK | pk_ | 主键 |
| FK | fk_ | 外键 |
| UK | uk_ | 唯一 |
| CK | ck_ | 检查 |
| NN | nn_ | 非空（可选，多隐含） |

```sql
-- 批量校验约束是否启用
SELECT conname, contype, convalidated
FROM sys_constraint c
JOIN sys_class t ON c.conrelid = t.oid
WHERE t.relname = '<table_name>';

-- 大表加 CHECK/ FK 可用 NOT VALID + VALIDATE CONSTRAINT 避免长锁
ALTER TABLE order_item
    ADD CONSTRAINT fk_order_item_order
    FOREIGN KEY (order_id) REFERENCES orders(order_id) NOT VALID;
ALTER TABLE order_item VALIDATE CONSTRAINT fk_order_item_order;
```

## 八、与 Oracle / PostgreSQL 差异

| 维度 | Oracle | Kingbase |
|------|--------|----------|
| 主键生成 | SEQUENCE/IDENTITY(12c) | IDENTITY/SERIAL/SEQUENCE |
| CHECK | 支持 | 支持（同 PG） |
| 命名规范 | 系统自动 SYS_C | 建议显式命名 |
| NOT VALID 加约束 | 无 | 支持（VALIDATE 后生效） |
| 系统视图 | USER_CONSTRAINTS | sys_constraint / sys_indexes |

## 九、反模式

| 反模式 | 风险 | 建议 |
|--------|------|------|
| 无主键 | 无法定位行、复制困难 | 必有 PK |
| 分区表 PK 缺分区键 | 建表失败 | PK 含分区键 |
| FK 列无索引 | 级联慢、锁表 | FK 列建索引 |
| 用触发器代替 CHECK | 难维护 | 优先 CHECK |
| 滥用 ON DELETE CASCADE | 误删扩散 | 默认 RESTRICT |
