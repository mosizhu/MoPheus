---


name: "db-dm-er-model-design"
description: "达梦业务数据建模技能。核心能力：从业务需求出发完成概念模型、逻辑模型、物理模型三级建模，识别核心实体与实体间关系（1:1/1:N/N:N），输出ER图描述、关系模式与建表DDL草案。适用场景：新业务系统上线前的表结构设计、业务需求转数据模型、数据库Schema评审准备。禁用场景：不连接数据库执行建表DDL、不执行数据变更。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦数据库实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦 业务数据建模（ER模型设计）

从业务需求出发完成达梦数据库的概念模型、逻辑模型和物理模型三级建模，识别实体关系并输出ER图描述和DDL草案。

## 核心能力
- 概念模型设计（识别实体与关系）
- 逻辑模型设计（关系模式与范式化）
- 物理模型设计（达梦DDL草案与类型选择）
- 实体关系识别（1:1/1:N/N:N）
- ER图描述输出
- 达梦Oracle兼容模式适配

## 适用场景
- 新业务系统上线前的表结构设计
- 业务需求转数据模型
- 数据库Schema评审准备
- 概念模型到物理模型落地
- Oracle迁移到达梦的模型适配

## 禁用场景
- 仅产出模型与DDL草案
- 不连接数据库执行建表DDL
- 不执行数据变更
- 涉及分库分表仅给出逻辑分片建议

## 概念模型设计

### 实体识别与关系定义

```text
示例业务场景: 电商订单系统

核心实体:
1. 客户(CUSTOMER) - 一个人或组织
2. 商品(PRODUCT) - 可售卖的物品
3. 订单(ORDER) - 客户的购买记录
4. 订单明细(ORDER_ITEM) - 订单中的商品明细
5. 供应商(SUPPLIER) - 商品供应方

实体关系:
- 客户 1:N 订单        (一个客户可有多笔订单)
- 订单 1:N 订单明细     (一笔订单包含多个商品明细)
- 商品 1:N 订单明细     (一个商品可出现在多笔订单中)
- 供应商 1:N 商品      (一个供应商提供多个商品)
- 客户 N:N 商品        (通过订单明细间接关联)

ER图描述:
[CUSTOMER] --1:N--> [ORDER] --1:N--> [ORDER_ITEM] <--N:1-- [PRODUCT]
                                                       [PRODUCT] <--N:1-- [SUPPLIER]
```

## 逻辑模型设计

### 关系模式

```text
关系模式（3NF）:

CUSTOMER(CUST_ID, CUST_NAME, PHONE, EMAIL, ADDRESS, CREATE_TIME, STATUS)
  主键: CUST_ID

SUPPLIER(SUPPLIER_ID, SUPPLIER_NAME, CONTACT_PHONE, CONTACT_EMAIL, ADDRESS)
  主键: SUPPLIER_ID

PRODUCT(PRODUCT_ID, PRODUCT_NAME, SUPPLIER_ID, CATEGORY, PRICE, STOCK_QTY, STATUS)
  主键: PRODUCT_ID
  外键: SUPPLIER_ID -> SUPPLIER(SUPPLIER_ID)

ORDERS(ORDER_ID, ORDER_NO, CUST_ID, ORDER_DATE, TOTAL_AMOUNT, STATUS, CREATE_TIME)
  主键: ORDER_ID
  外键: CUST_ID -> CUSTOMER(CUST_ID)

ORDER_ITEM(ITEM_ID, ORDER_ID, PRODUCT_ID, QTY, UNIT_PRICE, SUBTOTAL)
  主键: ITEM_ID
  外键: ORDER_ID -> ORDERS(ORDER_ID)
  外键: PRODUCT_ID -> PRODUCT(PRODUCT_ID)
  唯一约束: (ORDER_ID, PRODUCT_ID)
```

### 范式化与反范式化决策

```text
范式化原则:
- 3NF: 消除传递依赖，每个非主属性只依赖于主键
- BCNF: 消除主属性间的部分依赖

反范式化建议:
1. ORDER_ITEM中冗余PRODUCT_NAME（避免JOIN取商品名）
   - 场景: 订单查询频繁需要显示商品名
   - 代价: 商品名变更时需同步更新

2. ORDERS中冗余CUST_NAME（避免JOIN取客户名）
   - 场景: 订单列表高频显示客户名
   - 代价: 客户名变更时需同步更新

3. PRODUCT中冗余SUPPLIER_NAME
   - 场景: 商品列表高频显示供应商名
   - 代价: 供应商名变更时需同步更新

决策原则:
- 写多读少的表保持3NF
- 读多写少的表适度反范式化
- 历史数据（如订单）必须冗余（快照模式）
```

## 物理模型设计（达梦DDL草案）

```sql
-- 客户表
CREATE TABLE CUSTOMER (
  CUST_ID     BIGINT IDENTITY(1,1) NOT NULL,
  CUST_NAME   VARCHAR(100)  NOT NULL,
  PHONE       VARCHAR(20),
  EMAIL       VARCHAR(100),
  ADDRESS     VARCHAR(500),
  STATUS      CHAR(2)       DEFAULT '01',
  CREATE_TIME DATE          DEFAULT SYSDATE,
  UPDATE_TIME DATE          DEFAULT SYSDATE,
  CONSTRAINT PK_CUSTOMER PRIMARY KEY (CUST_ID),
  CONSTRAINT UQ_CUSTOMER_PHONE UNIQUE (PHONE)
);

COMMENT ON TABLE CUSTOMER IS '客户信息表';
COMMENT ON COLUMN CUSTOMER.CUST_ID IS '客户ID，自增主键';
COMMENT ON COLUMN CUSTOMER.CUST_NAME IS '客户姓名';
COMMENT ON COLUMN CUSTOMER.PHONE IS '手机号';
COMMENT ON COLUMN CUSTOMER.STATUS IS '状态: 01-正常, 02-冻结, 03-注销';

-- 供应商表
CREATE TABLE SUPPLIER (
  SUPPLIER_ID    BIGINT IDENTITY(1,1) NOT NULL,
  SUPPLIER_NAME  VARCHAR(200) NOT NULL,
  CONTACT_PHONE  VARCHAR(20),
  CONTACT_EMAIL  VARCHAR(100),
  ADDRESS        VARCHAR(500),
  STATUS         CHAR(2)      DEFAULT '01',
  CREATE_TIME    DATE         DEFAULT SYSDATE,
  CONSTRAINT PK_SUPPLIER PRIMARY KEY (SUPPLIER_ID)
);

-- 商品表
CREATE TABLE PRODUCT (
  PRODUCT_ID    BIGINT IDENTITY(1,1) NOT NULL,
  PRODUCT_NAME  VARCHAR(200) NOT NULL,
  SUPPLIER_ID   BIGINT        NOT NULL,
  CATEGORY      VARCHAR(50),
  PRICE         DECIMAL(18,2) NOT NULL,
  STOCK_QTY     INT           DEFAULT 0,
  STATUS        CHAR(2)       DEFAULT '01',
  CREATE_TIME   DATE          DEFAULT SYSDATE,
  UPDATE_TIME   DATE          DEFAULT SYSDATE,
  CONSTRAINT PK_PRODUCT PRIMARY KEY (PRODUCT_ID),
  CONSTRAINT FK_PRODUCT_SUPPLIER FOREIGN KEY (SUPPLIER_ID)
    REFERENCES SUPPLIER(SUPPLIER_ID),
  CONSTRAINT CHK_PRICE_POSITIVE CHECK (PRICE > 0),
  CONSTRAINT CHK_STOCK_NON_NEG CHECK (STOCK_QTY >= 0)
);

CREATE INDEX IDX_PRODUCT_SUPPLIER ON PRODUCT(SUPPLIER_ID);
CREATE INDEX IDX_PRODUCT_CATEGORY ON PRODUCT(CATEGORY);

-- 订单表
CREATE TABLE ORDERS (
  ORDER_ID      BIGINT IDENTITY(1,1) NOT NULL,
  ORDER_NO      VARCHAR(32)   NOT NULL,
  CUST_ID       BIGINT        NOT NULL,
  ORDER_DATE    DATE          NOT NULL,
  TOTAL_AMOUNT  DECIMAL(18,2) NOT NULL,
  STATUS        CHAR(2)       DEFAULT '01',
  CREATE_TIME   DATE          DEFAULT SYSDATE,
  UPDATE_TIME   DATE          DEFAULT SYSDATE,
  CONSTRAINT PK_ORDERS PRIMARY KEY (ORDER_ID),
  CONSTRAINT FK_ORDERS_CUSTOMER FOREIGN KEY (CUST_ID)
    REFERENCES CUSTOMER(CUST_ID),
  CONSTRAINT UQ_ORDER_NO UNIQUE (ORDER_NO)
);

CREATE INDEX IDX_ORDERS_CUST_DATE ON ORDERS(CUST_ID, ORDER_DATE);
CREATE INDEX IDX_ORDERS_STATUS_DATE ON ORDERS(STATUS, ORDER_DATE);

-- 订单明细表
CREATE TABLE ORDER_ITEM (
  ITEM_ID      BIGINT IDENTITY(1,1) NOT NULL,
  ORDER_ID     BIGINT        NOT NULL,
  PRODUCT_ID   BIGINT        NOT NULL,
  PRODUCT_NAME VARCHAR(200) NOT NULL,  -- 冗余字段（快照）
  QTY          INT           NOT NULL,
  UNIT_PRICE   DECIMAL(18,2) NOT NULL,
  SUBTOTAL     DECIMAL(18,2) NOT NULL,
  CONSTRAINT PK_ORDER_ITEM PRIMARY KEY (ITEM_ID),
  CONSTRAINT FK_ITEM_ORDER FOREIGN KEY (ORDER_ID)
    REFERENCES ORDERS(ORDER_ID),
  CONSTRAINT FK_ITEM_PRODUCT FOREIGN KEY (PRODUCT_ID)
    REFERENCES PRODUCT(PRODUCT_ID),
  CONSTRAINT UQ_ORDER_PRODUCT UNIQUE (ORDER_ID, PRODUCT_ID),
  CONSTRAINT CHK_QTY_POSITIVE CHECK (QTY > 0),
  CONSTRAINT CHK_SUBTOTAL CHECK (SUBTOTAL = QTY * UNIT_PRICE)
);

CREATE INDEX IDX_ITEM_ORDER ON ORDER_ITEM(ORDER_ID);
CREATE INDEX IDX_ITEM_PRODUCT ON ORDER_ITEM(PRODUCT_ID);
```

## 达梦Oracle兼容模式适配

```sql
-- Oracle兼容模式下可使用Oracle语法
-- SEQUENCE替代IDENTITY
CREATE SEQUENCE SEQ_CUST_ID START WITH 1 INCREMENT BY 1 NOCACHE;

CREATE TABLE CUSTOMER (
  CUST_ID     BIGINT NOT NULL,
  CUST_NAME   VARCHAR2(100) NOT NULL,
  PHONE       VARCHAR2(20),
  STATUS      CHAR(2) DEFAULT '01',
  CREATE_TIME DATE DEFAULT SYSDATE,
  CONSTRAINT PK_CUSTOMER PRIMARY KEY (CUST_ID)
);

-- 达梦兼容模式差异:
-- 1. VARCHAR2 等价于 VARCHAR
-- 2. NUMBER 可替代 DECIMAL
-- 3. IDENTITY 兼容 Oracle 12c+
-- 4. SEQUENCE 兼容 Oracle
-- 5. NVL/DECODE 函数兼容
```

## 建模检查清单

1. 实体识别是否完整覆盖业务需求
2. 实体关系（1:1/1:N/N:N）是否正确
3. 外键关系是否合理
4. 范式化与反范式化决策是否有据可依
5. 字段类型是否匹配达梦特性
6. 主键策略是否适合部署架构
7. 索引是否覆盖高频查询
8. 约束（CHECK/UNIQUE）是否完整
9. 注释（COMMENT）是否完整
10. Oracle兼容模式适配是否考虑
