---
name: "db-kingbase-er-model-design"
description: "Kingbase业务数据建模技能。从业务需求出发完成概念模型、逻辑模型、物理模型三级建模，识别核心实体与实体间关系（1:1/1:N/N:N），输出ER图描述、关系模式与建表DDL草案。注意Kingbase使用sys_前缀系统视图与Oracle兼容特性。适用场景：日常运维与故障排查中对应场景的查询/分析与方案输出。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
version: "v1.0.0"
tags:
  - "db-ops"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标Kingbase实例地址"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---

# Kingbase 业务数据建模与ER模型设计

## 一、建模流程

```
业务需求分析 → 概念模型(ER图) → 逻辑模型(关系模式) → 物理模型(DDL草案)
     │              │                  │                    │
  识别实体      实体关系图          规范化设计           表/索引/约束
  识别属性      基数标注            范式优化             分区策略
  识别关系      1:1/1:N/N:N        反范式取舍           存储参数
```

## 二、概念模型设计

### 2.1 实体识别

以电商平台为例：

| 实体 | 说明 | 核心属性 |
|------|------|---------|
| 用户(Customer) | 平台注册用户 | 用户ID, 用户名, 手机号, 邮箱, 注册时间 |
| 商品(Product) | 平台商品 | 商品ID, 商品名, 分类, 价格, 库存 |
| 订单(Order) | 用户下单记录 | 订单ID, 用户ID, 下单时间, 总金额, 状态 |
| 订单明细(OrderItem) | 订单商品明细 | 明细ID, 订单ID, 商品ID, 数量, 单价 |
| 支付(Payment) | 订单支付记录 | 支付ID, 订单ID, 支付方式, 金额, 支付时间 |

### 2.2 关系识别

| 关系 | 基数 | 说明 |
|------|------|------|
| 用户-订单 | 1:N | 一个用户多个订单 |
| 订单-订单明细 | 1:N | 一个订单多个明细 |
| 商品-订单明细 | 1:N | 一个商品出现在多个明细 |
| 订单-支付 | 1:1 | 一个订单一个支付记录 |

### 2.3 ER图描述（文本）

```
[用户] 1───────N [订单] 1───────N [订单明细] N───────1 [商品]
                                    │
                                    │ 1
                                    │
                                    │ 1
                                 [支付]
```

## 三、逻辑模型设计

### 3.1 关系模式（第三范式）

```
用户(Customer)
  (user_id PK, username, phone, email, created_at)

商品(Product)
  (product_id PK, product_name, category_id FK, price, stock, created_at)

商品分类(Category)
  (category_id PK, category_name, parent_id FK)

订单(Order)
  (order_id PK, user_id FK, order_date, total_amount, status)

订单明细(OrderItem)
  (item_id PK, order_id FK, product_id FK, quantity, unit_price, subtotal)

支付(Payment)
  (payment_id PK, order_id FK, payment_method, amount, payment_time, payment_status)
```

### 3.2 范式优化分析

| 范式 | 检查项 | 当前状态 | 优化建议 |
|------|--------|---------|---------|
| 1NF | 属性原子性 | 满足 | - |
| 2NF | 非主属性完全依赖主键 | 满足 | - |
| 3NF | 消除传递依赖 | 满足 | - |
| 反范式 | 查询性能优化 | 部分冗余 | 订单明细冗余商品名（减少JOIN） |

### 3.3 反范式取舍

| 反范式项 | 场景 | 收益 | 代价 | 建议 |
|---------|------|------|------|------|
| 订单明细冗余商品名 | 订单查询频繁 | 减少JOIN | 商品改名需同步 | 推荐 |
| 订单冗余用户名 | 订单列表展示 | 减少JOIN | 用户改名需同步 | 推荐 |
| 商品冗余分类名 | 商品搜索展示 | 减少JOIN | 分类改名需同步 | 不推荐（层级变化频繁） |

## 四、物理模型设计（DDL草案）

### 4.1 表结构DDL

```sql
-- 商品分类表
CREATE TABLE category (
    category_id   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    category_name VARCHAR(100) NOT NULL,
    parent_id     BIGINT REFERENCES category(category_id),
    sort_order    INT DEFAULT 0,
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 用户表
CREATE TABLE customer (
    user_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username    VARCHAR(50) NOT NULL UNIQUE,
    phone       VARCHAR(20),
    email       VARCHAR(100),
    password_hash VARCHAR(256) NOT NULL,
    status      SMALLINT DEFAULT 1,  -- 1=active, 0=disabled
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 商品表
CREATE TABLE product (
    product_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_name  VARCHAR(200) NOT NULL,
    category_id   BIGINT NOT NULL REFERENCES category(category_id),
    price         NUMERIC(10,2) NOT NULL CHECK (price > 0),
    stock         INT NOT NULL DEFAULT 0 CHECK (stock >= 0),
    description   TEXT,
    status        SMALLINT DEFAULT 1,
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 订单表
CREATE TABLE orders (
    order_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id       BIGINT NOT NULL REFERENCES customer(user_id),
    order_no      VARCHAR(32) NOT NULL UNIQUE,
    order_date    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    total_amount  NUMERIC(12,2) NOT NULL CHECK (total_amount >= 0),
    status        VARCHAR(20) NOT NULL DEFAULT 'pending',
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 订单明细表
CREATE TABLE order_item (
    item_id       BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id      BIGINT NOT NULL REFERENCES orders(order_id),
    product_id    BIGINT NOT NULL REFERENCES product(product_id),
    product_name  VARCHAR(200) NOT NULL,  -- 反范式冗余
    quantity      INT NOT NULL CHECK (quantity > 0),
    unit_price    NUMERIC(10,2) NOT NULL CHECK (unit_price > 0),
    subtotal      NUMERIC(12,2) GENERATED ALWAYS AS (quantity * unit_price) STORED
);

-- 支付表
CREATE TABLE payment (
    payment_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id        BIGINT NOT NULL UNIQUE REFERENCES orders(order_id),
    payment_method  VARCHAR(20) NOT NULL,
    amount          NUMERIC(12,2) NOT NULL CHECK (amount > 0),
    payment_time    TIMESTAMP,
    payment_status  VARCHAR(20) NOT NULL DEFAULT 'pending',
    transaction_no  VARCHAR(64) UNIQUE,
    created_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

### 4.2 索引策略

```sql
-- 用户表索引
CREATE INDEX idx_customer_phone ON customer(phone);
CREATE INDEX idx_customer_email ON customer(email);
CREATE INDEX idx_customer_status ON customer(status);

-- 商品表索引
CREATE INDEX idx_product_category ON product(category_id);
CREATE INDEX idx_product_name ON product USING gin(to_tsvector('simple', product_name));
CREATE INDEX idx_product_status ON product(status);

-- 订单表索引
CREATE INDEX idx_orders_user_id ON orders(user_id);
CREATE INDEX idx_orders_order_date ON orders(order_date);
CREATE INDEX idx_orders_status ON orders(status);
CREATE INDEX idx_orders_order_no ON orders(order_no);

-- 订单明细表索引
CREATE INDEX idx_order_item_order_id ON order_item(order_id);
CREATE INDEX idx_order_item_product_id ON order_item(product_id);

-- 支付表索引
CREATE INDEX idx_payment_order_id ON payment(order_id);
CREATE INDEX idx_payment_transaction_no ON payment(transaction_no);
CREATE INDEX idx_payment_status ON payment(payment_status);
```

### 4.3 分区策略建议

```sql
-- 订单表按时间范围分区（数据量大时）
CREATE TABLE orders_partitioned (
    order_id      BIGINT GENERATED ALWAYS AS IDENTITY,
    user_id       BIGINT NOT NULL,
    order_no      VARCHAR(32) NOT NULL,
    order_date    TIMESTAMP NOT NULL,
    total_amount  NUMERIC(12,2) NOT NULL,
    status        VARCHAR(20) NOT NULL DEFAULT 'pending'
) PARTITION BY RANGE (order_date);

-- 按月分区
CREATE TABLE orders_202601 PARTITION OF orders_partitioned
    FOR VALUES FROM ('2026-01-01') TO ('2026-02-01');
CREATE TABLE orders_202602 PARTITION OF orders_partitioned
    FOR VALUES FROM ('2026-02-01') TO ('2026-03-01');
-- ...

-- 默认分区
CREATE TABLE orders_default PARTITION OF orders_partitioned DEFAULT;
```

## 五、Kingbase Oracle兼容模式注意事项

```sql
-- Oracle兼容模式下可使用Oracle风格DDL
-- 1. 使用SEQUENCE代替IDENTITY（Oracle风格）
CREATE SEQUENCE seq_customer START WITH 1 INCREMENT BY 1;
CREATE TABLE customer_ora (
    user_id     BIGINT DEFAULT seq_customer.NEXTVAL PRIMARY KEY,
    username    VARCHAR2(50) NOT NULL UNIQUE,  -- VARCHAR2兼容
    created_at  DATE DEFAULT SYSDATE  -- DATE/SYSDATE兼容
);

-- 2. 使用NUMBER代替NUMERIC（Oracle风格）
-- NUMBER(10,2) 等价于 NUMERIC(10,2)

-- 3. 注意Oracle兼容模式下的空字符串行为
SHOW ora_input_emptystr_isnull;
```

## 六、建模输出清单

| 产出物 | 格式 | 说明 |
|--------|------|------|
| ER图描述 | 文本 | 实体关系与基数 |
| 关系模式 | 文本 | 第三范式关系模式 |
| DDL草案 | SQL | 完整建表语句 |
| 索引策略 | SQL | 推荐索引创建语句 |
| 分区策略 | SQL | 大表分区方案 |
| 反范式建议 | 表格 | 冗余字段取舍分析 |
