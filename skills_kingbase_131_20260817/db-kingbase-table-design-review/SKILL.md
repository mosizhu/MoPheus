---
name: "db-kingbase-table-design-review"
description: "Kingbase单表结构设计评审与建议技能。覆盖字段类型选型（INT/BIGINT、VARCHAR/TEXT、NUMERIC、TIMESTAMP、JSONB）、范式与反范式取舍、主键策略（SEQUENCE/UUID/雪花）、索引策略建议。注意Kingbase使用sys_前缀系统视图与Oracle兼容特性。适用场景：日常运维与故障排查中对应场景的查询/分析与方案输出。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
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

# Kingbase 单表结构设计评审与建议

## 一、字段类型选型

### 1.1 整数类型

| 类型 | 存储空间 | 范围 | 适用场景 | Oracle兼容 |
|------|---------|------|---------|-----------|
| SMALLINT | 2字节 | -32768~32767 | 状态码/枚举 | NUMBER(5) |
| INTEGER | 4字节 | -21亿~21亿 | 常规整数 | NUMBER(10) |
| BIGINT | 8字节 | ±9.2×10^18 | 自增ID/大数值 | NUMBER(19) |
| SERIAL | 4字节 | 同INTEGER | 自增列 | - |
| BIGSERIAL | 8字节 | 同BIGINT | 自增大ID | - |

```sql
-- 推荐：使用IDENTITY列（Kingbase V8R6+/V9推荐）
CREATE TABLE example (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR(100)
);

-- Oracle兼容模式：使用SEQUENCE
CREATE SEQUENCE seq_example START 1;
CREATE TABLE example_ora (
    id NUMBER(19) DEFAULT seq_example.NEXTVAL PRIMARY KEY,
    name VARCHAR2(100)
);
```

### 1.2 字符串类型

| 类型 | 说明 | 适用场景 | 注意事项 |
|------|------|---------|---------|
| VARCHAR(n) | 变长，有长度限制 | 大多数字符串 | 推荐，空间效率高 |
| TEXT | 变长，无限制 | 长文本/JSON | 不影响性能，但无法设默认长度检查 |
| CHAR(n) | 定长 | 固定长度编码 | 不推荐（浪费空间） |
| VARCHAR2(n) | Oracle兼容 | Oracle迁移 | Kingbase Oracle模式下兼容 |

```sql
-- 推荐
CREATE TABLE example (
    username VARCHAR(50) NOT NULL,       -- 用户名限制50字符
    email VARCHAR(255),                   -- 邮箱
    description TEXT,                     -- 不限长描述
    code CHAR(8)                          -- 仅固定长度编码（如需）
);
```

### 1.3 精确数值类型

| 类型 | 说明 | 适用场景 | 注意事项 |
|------|------|---------|---------|
| NUMERIC(p,s) | 精确十进制 | 金额/精度要求高 | 计算稍慢 |
| NUMBER(p,s) | Oracle兼容 | Oracle迁移 | 等价NUMERIC |
| REAL | 4字节浮点 | 近似计算 | 不推荐金额 |
| DOUBLE PRECISION | 8字节浮点 | 科学计算 | 不推荐金额 |

```sql
-- 金额字段必须使用NUMERIC
CREATE TABLE product (
    price NUMERIC(10,2) NOT NULL CHECK (price >= 0),  -- 最大99999999.99
    discount NUMERIC(5,4) DEFAULT 1.0 CHECK (discount >= 0 AND discount <= 1)
);
```

### 1.4 时间类型

| 类型 | 存储空间 | 精度 | 适用场景 | Oracle兼容 |
|------|---------|------|---------|-----------|
| DATE | 4字节 | 秒 | 仅日期 | DATE(含时间) |
| TIMESTAMP | 8字节 | 微秒 | 日期+时间 | TIMESTAMP |
| TIMESTAMPTZ | 8字节 | 微秒 | 带时区 | TIMESTAMP WITH TZ |
| INTERVAL | 12字节 | 微秒 | 时间间隔 | INTERVAL |

```sql
-- 推荐
CREATE TABLE example (
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,     -- 创建时间
    updated_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,     -- 更新时间
    event_date  DATE,                                      -- 仅日期
    expire_time TIMESTAMPTZ                                -- 带时区过期时间
);

-- Oracle兼容模式注意：Oracle的DATE包含时间部分
-- Kingbase标准模式的DATE不包含时间，需注意迁移差异
```

### 1.5 JSON类型

| 类型 | 说明 | 适用场景 |
|------|------|---------|
| JSON | 文本存储JSON | 简单JSON存储 |
| JSONB | 二进制存储JSON | 支持索引、查询性能好 |

```sql
-- 推荐：使用JSONB（支持GIN索引）
CREATE TABLE example (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    attributes JSONB NOT NULL DEFAULT '{}'
);

-- JSONB查询与索引
CREATE INDEX idx_attributes ON example USING gin(attributes);
SELECT * FROM example WHERE attributes @> '{"category": "electronics"}';
SELECT * FROM example WHERE attributes->>'brand' = 'Kingbase';
```

## 二、主键策略

### 2.1 主键方案对比

| 策略 | 优点 | 缺点 | 适用场景 |
|------|------|------|---------|
| IDENTITY自增 | 简单、有序、索引友好 | 单库自增、暴露ID规律 | 单库OLTP |
| SEQUENCE | Oracle兼容、灵活 | 需手动管理 | Oracle迁移 |
| UUID | 全局唯一、无暴露 | 16字节、索引碎片化 | 分布式/合并 |
| 雪花ID | 有序、分布式 | 需时钟同步 | 分布式高并发 |
| 自然主键 | 业务含义 | 可能变更 | 小表/字典表 |

```sql
-- 方案1: IDENTITY（推荐单库）
CREATE TABLE t1 (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY
);

-- 方案2: SEQUENCE（Oracle兼容）
CREATE SEQUENCE seq_t2 START 1;
CREATE TABLE t2 (
    id BIGINT DEFAULT seq_t2.NEXTVAL PRIMARY KEY
);

-- 方案3: UUID
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE TABLE t3 (
    id UUID DEFAULT uuid_generate_v4() PRIMARY KEY
);

-- 方案4: 雪花ID（应用层生成或自定义函数）
CREATE TABLE t4 (
    id BIGINT PRIMARY KEY  -- 应用层插入雪花ID
);
```

## 三、索引策略建议

### 3.1 索引类型选型

| 索引类型 | 适用场景 | 说明 |
|---------|---------|------|
| B-tree | 等值/范围/排序 | 默认索引类型 |
| Hash | 仅等值查询 | 不支持范围 |
| GIN | JSONB/数组/全文检索 | 多值列 |
| GiST | 地理空间/范围 | 空间数据 |
| BRIN | 大表有序列 | 空间效率高 |
| 部分索引 | 仅索引满足条件的行 | 节省空间 |
| 表达式索引 | 函数/表达式查询 | 消除函数索引失效 |

```sql
-- B-tree（默认）
CREATE INDEX idx_name ON products(product_name);

-- GIN索引（JSONB/全文检索）
CREATE INDEX idx_attributes ON products USING gin(attributes);
CREATE INDEX idx_search ON products USING gin(to_tsvector('simple', product_name));

-- 部分索引（仅活跃商品）
CREATE INDEX idx_active_products ON products(category_id) WHERE status = 1;

-- 表达式索引（大小写不敏感查询）
CREATE INDEX idx_lower_email ON customers(LOWER(email));

-- BRIN索引（大表时间列）
CREATE INDEX idx_brin_created ON log_table USING brin(created_at);
```

### 3.2 联合索引最左前缀原则

```sql
-- 联合索引(A, B, C)支持的查询:
-- WHERE A = ?           ✓ 使用索引
-- WHERE A = ? AND B = ? ✓ 使用索引
-- WHERE A = ? AND B = ? AND C = ? ✓ 使用索引
-- WHERE B = ?           ✗ 不使用索引
-- WHERE A = ? AND C = ? ✓ 部分使用索引(仅A)

-- 设计原则：选择性高的列放前面
CREATE INDEX idx_order ON orders(user_id, order_date, status);
-- user_id选择性最高放第一
```

## 四、范式与反范式取舍

| 维度 | 范式设计 | 反范式设计 |
|------|---------|-----------|
| 数据冗余 | 无冗余 | 有意冗余 |
| 一致性 | 强一致 | 需同步维护 |
| 查询性能 | JOIN多 | JOIN少 |
| 写入性能 | 单表写入 | 需多表同步 |
| 适用场景 | OLTP核心 | 报表/读密集 |

```sql
-- 范式设计（3NF）
CREATE TABLE order_item (
    item_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id BIGINT NOT NULL REFERENCES orders(order_id),
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    quantity INT NOT NULL,
    unit_price NUMERIC(10,2) NOT NULL
);

-- 反范式设计（冗余商品名，减少JOIN）
CREATE TABLE order_item_denorm (
    item_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id BIGINT NOT NULL REFERENCES orders(order_id),
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    product_name VARCHAR(200) NOT NULL,  -- 冗余字段
    quantity INT NOT NULL,
    unit_price NUMERIC(10,2) NOT NULL
);
```

## 五、约束设计

```sql
CREATE TABLE example (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username VARCHAR(50) NOT NULL,
    age INT CHECK (age >= 0 AND age <= 150),
    email VARCHAR(255) UNIQUE,
    status SMALLINT DEFAULT 1 CHECK (status IN (0, 1, 2)),
    parent_id BIGINT REFERENCES example(id) ON DELETE SET NULL,
    metadata JSONB DEFAULT '{}' CHECK (metadata ? 'type')
);
```

## 六、评审输出模板

| 评审项 | 当前设计 | 建议 | 优先级 |
|--------|---------|------|--------|
| 主键策略 | - | - | - |
| 字段类型 | - | - | - |
| 索引设计 | - | - | - |
| 约束完整性 | - | - | - |
| 分区策略 | - | - | - |
| 范式/反范式 | - | - | - |
