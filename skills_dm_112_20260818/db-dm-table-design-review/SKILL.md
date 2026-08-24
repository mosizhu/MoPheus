---


name: "db-dm-table-design-review"
description: "达梦单表结构设计评审与建议技能。核心能力：字段类型选型（INT/BIGINT/VARCHAR/CHAR/DECIMAL/NUMBER/DATE/TIMESTAMP/CLOB/BLOB）、范式与反范式取舍、主键策略（SEQUENCE/IDENTITY）、分区策略建议。适用场景：新建表结构评审、存量表性能与存储问题排查、字段类型优化咨询。禁用场景：不连接数据库执行DDL、不修改表结构。"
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
# 达梦 单表结构设计评审

评审达梦数据库的单表结构设计，涵盖字段类型选型、范式与反范式取舍、主键策略和分区建议，考虑达梦Oracle兼容模式特性。

## 核心能力
- 字段类型选型建议（INT/BIGINT、VARCHAR/CHAR、DECIMAL/NUMBER、DATE/TIMESTAMP、CLOB/BLOB）
- 范式与反范式设计取舍
- 主键策略建议（SEQUENCE/IDENTITY/UUID/雪花）
- 索引策略建议（主键/二级/联合索引最左前缀）
- 分区策略建议
- 达梦Oracle兼容模式适配

## 适用场景
- 新建表结构评审
- 存量表性能与存储问题排查
- 字段类型优化咨询
- 索引设计建议
- Oracle迁移到达梦的表结构适配

## 禁用场景
- 仅产出评审结论与优化建议
- 不连接数据库执行DDL
- 不修改任何表结构
- 不执行在线DDL
- 自包含、单一职责

## 字段类型选型

### 整数类型

```sql
-- 达梦支持的整数类型及适用场景
-- TINYINT:   1字节, -128~127, 适用于布尔标记（0/1）
-- SMALLINT:  2字节, -32768~32767, 适用于小范围枚举
-- INT:       4字节, -21亿~21亿, 适用于一般整数
-- BIGINT:    8字节, -922京~922京, 适用于大范围ID、计数

-- 建表示例
CREATE TABLE EMPLOYEE (
  EMP_ID      BIGINT       NOT NULL,   -- 主键使用BIGINT
  DEPT_CODE   INT          NOT NULL,   -- 部门编码使用INT
  IS_ACTIVE   TINYINT      DEFAULT 1,  -- 布尔标记使用TINYINT
  SORT_ORDER  SMALLINT     DEFAULT 0   -- 排序号使用SMALLINT
);

-- 评审建议:
-- 1. 主键和ID类字段使用BIGINT，预留扩展空间
-- 2. 状态标记使用TINYINT(0/1)
-- 3. 枚举值范围小使用SMALLINT
-- 4. 避免使用NUMBER(10)替代INT（Oracle兼容模式特有）
```

### 字符串类型

```sql
-- VARCHAR与CHAR的选择
-- VARCHAR: 变长存储，节省空间，推荐用于大部分场景
-- CHAR:    定长存储，适合固定长度编码（如状态码、国家代码）
-- CLOB:    大文本，适用于超过4000字节的文本

CREATE TABLE PRODUCT (
  PRODUCT_CODE  VARCHAR(20)   NOT NULL,    -- 变长编码
  PRODUCT_NAME  VARCHAR(200)  NOT NULL,    -- 变长名称
  STATUS_CODE   CHAR(2)       DEFAULT '01', -- 固定长度状态码
  DESCRIPTION   VARCHAR(1000),              -- 中等长度描述
  CONTENT       CLOB                         -- 大文本内容
);

-- 评审建议:
-- 1. VARCHAR长度按实际需要设置，避免过长
-- 2. 固定长度编码使用CHAR
-- 3. 超过4000字节使用CLOB
-- 4. 达梦Oracle兼容模式下VARCHAR2与VARCHAR等价
```

### 数值类型

```sql
-- DECIMAL/NUMBER类型选型
-- DECIMAL(p,s): 精确数值，p为精度，s为小数位
-- NUMBER: Oracle兼容模式下的通用数值类型

CREATE TABLE ORDER_DETAIL (
  ORDER_ID     BIGINT         NOT NULL,
  UNIT_PRICE   DECIMAL(18,4)  NOT NULL,  -- 单价，4位小数
  QUANTITY     INT            NOT NULL,  -- 数量
  DISCOUNT     DECIMAL(5,2)   DEFAULT 0, -- 折扣率
  TOTAL_AMOUNT DECIMAL(18,2)  NOT NULL   -- 总金额，2位小数
);

-- 评审建议:
-- 1. 金额使用DECIMAL(18,2)或DECIMAL(18,4)
-- 2. 不要使用FLOAT/DOUBLE存储金额（精度问题）
-- 3. Oracle兼容模式下可使用NUMBER(18,2)
-- 4. 比率/百分比使用DECIMAL(5,2)
```

### 日期时间类型

```sql
-- 日期时间类型选型
-- DATE:      日期+时间（秒级），适用于大部分场景
-- TIMESTAMP: 时间戳（微秒/纳秒级），适用于高精度时间
-- TIME:      仅时间，适用于日程类

CREATE TABLE ORDER_LOG (
  LOG_ID        BIGINT    NOT NULL,
  ORDER_ID      BIGINT    NOT NULL,
  CREATE_TIME   DATE     DEFAULT SYSDATE,      -- 创建时间
  UPDATE_TIME   DATE     DEFAULT SYSDATE,      -- 更新时间
  EXACT_TIME    TIMESTAMP DEFAULT SYSTIMESTAMP  -- 精确时间戳
);

-- 评审建议:
-- 1. 一般业务时间使用DATE类型（含日期和时间到秒）
-- 2. 需要微秒级精度使用TIMESTAMP
-- 3. 统一使用SYSDATE作为默认值
-- 4. Oracle兼容模式下DATE与Oracle一致（含时分秒）
```

## 主键策略

```sql
-- 方案1: IDENTITY自增主键（达梦原生支持）
CREATE TABLE ORDERS (
  ORDER_ID BIGINT IDENTITY(1, 1) NOT NULL,
  ORDER_NO VARCHAR(32) NOT NULL,
  PRIMARY KEY (ORDER_ID)
);

-- 方案2: SEQUENCE + 触发器（Oracle兼容模式）
CREATE SEQUENCE SEQ_ORDER_ID START WITH 1 INCREMENT BY 1 NOCACHE;

CREATE TABLE ORDERS (
  ORDER_ID BIGINT NOT NULL,
  ORDER_NO VARCHAR(32) NOT NULL,
  PRIMARY KEY (ORDER_ID)
);

-- 方案3: 应用层生成（雪花算法/UUID）
CREATE TABLE ORDERS (
  ORDER_ID VARCHAR(32) NOT NULL,  -- 雪花算法生成的ID
  ORDER_NO VARCHAR(32) NOT NULL,
  PRIMARY KEY (ORDER_ID)
);

-- 评审建议:
-- 1. 单机环境推荐IDENTITY自增主键
-- 2. 分布式环境推荐应用层生成（雪花算法）
-- 3. Oracle兼容模式迁移场景使用SEQUENCE
-- 4. 避免使用UUID作为聚簇索引主键（随机写入影响性能）
```

## 索引策略

```sql
-- 建表时创建索引示例
CREATE TABLE CUSTOMER_ORDER (
  ORDER_ID    BIGINT IDENTITY(1,1) NOT NULL,
  ORDER_NO    VARCHAR(32) NOT NULL,
  CUST_ID     BIGINT NOT NULL,
  ORDER_DATE  DATE NOT NULL,
  STATUS      CHAR(2) DEFAULT '01',
  AMOUNT      DECIMAL(18,2) NOT NULL,
  CREATE_TIME DATE DEFAULT SYSDATE,
  PRIMARY KEY (ORDER_ID),
  UNIQUE INDEX UQ_ORDER_NO (ORDER_NO),
  INDEX IDX_CUST_DATE (CUST_ID, ORDER_DATE),
  INDEX IDX_STATUS_DATE (STATUS, ORDER_DATE)
);

-- 评审建议:
-- 1. 主键自动创建聚簇索引
-- 2. 唯一约束创建唯一索引
-- 3. 联合索引遵循最左前缀原则
-- 4. 等值查询列在前，范围查询列在后
-- 5. 低选择性列（如STATUS）放在联合索引前部
```

## 分区策略建议

```sql
-- 范围分区（适用于时间序列数据）
CREATE TABLE ORDER_HISTORY (
  ORDER_ID    BIGINT NOT NULL,
  ORDER_NO    VARCHAR(32) NOT NULL,
  ORDER_DATE  DATE NOT NULL,
  AMOUNT      DECIMAL(18,2) NOT NULL,
  PRIMARY KEY (ORDER_ID, ORDER_DATE)
)
PARTITION BY RANGE (ORDER_DATE) (
  PARTITION P_202401 VALUES LESS THAN (TO_DATE('2024-02-01', 'YYYY-MM-DD')),
  PARTITION P_202402 VALUES LESS THAN (TO_DATE('2024-03-01', 'YYYY-MM-DD')),
  PARTITION P_202403 VALUES LESS THAN (TO_DATE('2024-04-01', 'YYYY-MM-DD')),
  PARTITION P_MAX VALUES LESS THAN (MAXVALUE)
);

-- 评审建议:
-- 1. 时间序列表使用范围分区，按月/季度分区
-- 2. 分区键应包含在主键中
-- 3. 设置MAXVALUE分区兜底
-- 4. 预创建未来分区
-- 5. 大表（>1000万行）考虑分区
```

## 设计评审检查清单

1. 字段类型是否匹配业务需求（避免过大或过小）
2. 金额是否使用DECIMAL（避免FLOAT/DOUBLE）
3. 主键策略是否适合部署架构（单机/分布式）
4. 索引是否覆盖高频查询条件
5. 联合索引列顺序是否合理
6. 大表是否考虑分区
7. 是否设置合理的默认值（SYSDATE等）
8. 是否考虑达梦Oracle兼容模式特性
