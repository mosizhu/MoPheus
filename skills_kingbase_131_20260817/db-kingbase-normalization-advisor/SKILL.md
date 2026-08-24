---
name: db-kingbase-normalization-advisor
description: "范式归一化建议：对关系模型做 1NF/2NF/3NF/BCNF 审查，识别传递依赖、部分依赖与冗余，给出规范化或反范式（适度冗余）取舍方案以平衡写入一致性与查询性能。适用场景：模型评审、冗余字段治理、读写性能权衡、历史表结构优化。禁用场景：不执行 ALTER TABLE 拆分/合并表、不改表结构、不迁移数据、不重建索引。"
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

# Kingbase 范式归一化建议

## 一、范式审查流程

```
收集关系模式 → 标注函数依赖 → 逐范式体检 → 识别异常(插入/更新/删除) → 规范化 or 反范式取舍
   │                │              │                │                      │
实体属性        FD/候选键      1NF/2NF/3NF       冗余/更新异常          性能 vs 一致
```

## 二、各范式判定标准

| 范式 | 要求 | 违规示例 | 修复 |
|------|------|---------|------|
| 1NF | 属性原子、无重复组 | 一个字段存多个手机号 | 拆分为行/子表 |
| 2NF | 非主属性完全依赖整主键 | 复合 PK 下部分依赖 | 拆出依赖部分键的表 |
| 3NF | 消除传递依赖 | 订单含客户地址（依赖客户ID） | 客户信息独立成表 |
| BCNF | 每个决定因素含候选键 | 多候选键互相决定 | 进一步拆分 |

## 三、典型反范式与修复

### 3.1 传递依赖（3NF 违规）

```sql
-- 违规：order 含 customer_name/customer_addr，依赖 customer_id 而非 order_id
CREATE TABLE orders_bad (
    order_id    BIGINT PRIMARY KEY,
    customer_id BIGINT,
    customer_name VARCHAR(50),     -- 传递依赖 customer_id
    customer_addr VARCHAR(200)     -- 传递依赖 customer_id
);

-- 规范：客户信息独立
CREATE TABLE customer (
    customer_id  BIGINT PRIMARY KEY,
    customer_name VARCHAR(50) NOT NULL,
    customer_addr VARCHAR(200)
);
CREATE TABLE orders (
    order_id    BIGINT PRIMARY KEY,
    customer_id BIGINT REFERENCES customer(customer_id)
);
```

### 3.2 部分依赖（2NF 违规）

```sql
-- 违规：order_item 主键(item_id, order_id)，product_name 仅依赖 product_id
-- 规范：明细只存外键，名称在 product 表
CREATE TABLE order_item (
    item_id     BIGINT PRIMARY KEY,
    order_id    BIGINT REFERENCES orders(order_id),
    product_id  BIGINT REFERENCES product(product_id),
    quantity    INT NOT NULL CHECK (quantity > 0)
);
```

### 3.3 重复组（1NF 违规）

```sql
-- 违规：phone_numbers 存 "138..,139.."
-- 规范：拆出联系人电话子表
CREATE TABLE customer_phone (
    id          BIGINT PRIMARY KEY,
    customer_id BIGINT REFERENCES customer(customer_id),
    phone       VARCHAR(20) NOT NULL
);
```

## 四、反范式（适度冗余）取舍

并非越高范式越好。以下场景可**有意反范式**：

| 反范式项 | 场景 | 收益 | 代价 | 同步策略 |
|---------|------|------|------|---------|
| 订单冗余用户名 | 订单列表展示 | 免 JOIN | 改名需同步 | 应用双写/触发器 |
| 明细冗余商品名/单价 | 历史快照 | 防改价影响历史 | 占用空间 | 写时定格 |
| 宽表聚合指标 | 报表查询 | 免多表 JOIN | 更新复杂 | 定时物化/触发器 |
| 计数冗余(评论数) | 列表高频读 | 免 COUNT | 写时+/-1 | 事务内维护 |

```sql
-- 反范式定格：明细单价写时固化，避免后续改价影响已成交订单
CREATE TABLE order_item (
    item_id    BIGINT PRIMARY KEY,
    product_id BIGINT REFERENCES product(product_id),
    product_name VARCHAR(200) NOT NULL,        -- 冗余定格
    unit_price   NUMERIC(10,2) NOT NULL,        -- 冗余定格
    quantity   INT NOT NULL
);
```

## 五、规范化决策矩阵

| 信号 | 倾向 | 动作 |
|------|------|------|
| 同值频繁更新（如客户改名） | 高范式 | 拆表消除冗余 |
| 大数据量宽表点查 | 反范式 | 冗余热点字段 |
| 报表/分析多表 JOIN | 反范式 | 物化视图/宽表 |
| OLTP 写入密集 | 高范式 | 保证一致性 |
| 历史/归档数据 | 反范式 | 定格快照 |

## 六、与 Oracle / PostgreSQL 差异

| 维度 | Oracle | Kingbase |
|------|--------|----------|
| 规范化原则 | 同关系理论 | 同关系理论 |
| 反范式实现 | 视图/冗余列 | 视图/冗余列/物化视图 |
| 触发器同步 | 支持 | 支持（触发器同 PG） |
| 系统视图 | USER_TAB_COLUMNS | sys_attribute / sys_class |

> 规范/反范式属设计方法论，Kingbase 与 Oracle/PG 无语法差异，差异仅在实现手段（物化视图、触发器语法一致）。

## 七、反模式

| 反模式 | 风险 | 建议 |
|--------|------|------|
| 过度冗余（全宽表） | 更新异常、空间膨胀 | 关键热点才冗余 |
| 过度范式（十级 JOIN） | 查询慢 | 报表层适度宽表 |
| 用 JSON 逃避建模 | 无约束、难查询 | 结构化字段仍用列 |
| 冗余无同步机制 | 数据不一致 | 触发器/应用双写 |
