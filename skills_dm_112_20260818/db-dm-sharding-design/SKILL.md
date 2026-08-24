---


name: "db-dm-sharding-design"
description: "达梦MPP分布式数据库分片方案设计技能（只读方案）。核心能力：设计DM MPP分片策略（哈希/范围/列表分布）、分片键选择与数据倾斜分析、跨节点JOIN评估、数据重分布策略。适用场景：DM MPP集群水平扩展规划、大表分片设计、分布式查询优化、数据倾斜治理。禁用场景：仅产出分片设计方案与评估结论，不执行实际分片、不修改表结构、不连接数据库执行DDL。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦MPP集群实例地址（host:port）"
  - name: "table_name"
    type: "string"
    required: true
    default: ""
    desc: "待分片的目标表名"
  - name: "shard_key_candidate"
    type: "string"
    required: false
    default: ""
    desc: "候选分片键清单，逗号分隔"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 MPP 分布式数据库分片方案设计

设计达梦MPP分布式数据库的水平分片方案，覆盖分片键选择、分片策略（哈希/范围/列表分布）、跨节点JOIN评估与数据倾斜治理。

## 核心能力
- 分片键选择分析（分布均匀性、查询路由效率、避免热点与跨节点）
- 分片策略设计（HASH分布/RANGE分布/LIST分布/复制表）
- 跨节点JOIN评估与优化（Colocate JOIN/广播JOIN/重分布JOIN）
- 数据倾斜检测与治理方案
- 分片数规划与扩容路线

## 适用场景
- DM MPP集群水平扩展规划
- 大表分片设计（单表数据量过大）
- 分布式查询优化（减少跨节点数据移动）
- 数据倾斜治理
- MPP集群扩容规划

## 禁用场景
- 不执行实际分片操作
- 不修改表结构
- 不连接数据库执行DDL
- 仅产出分片设计方案与评估结论

## 推理框架

```text
[用户请求: DM MPP分片设计]
    |
    +-- 数据量评估 --> 查询表行数/大小/增长趋势
    |
    +-- 分片键选择?
    |     +-- 高基数+查询必带 --> user_id/order_id (HASH分布)
    |     +-- 时间序列 --> create_time (RANGE分布)
    |     +-- 区域/租户 --> region_id/tenant_id (LIST分布)
    |     +-- 小维表 --> 复制表(全节点冗余)
    |
    +-- JOIN优化?
    |     +-- 同分片键 --> Colocate JOIN(无数据移动)
    |     +-- 不同分片键 --> 广播JOIN(小表) / 重分布JOIN(大表)
    |     +-- 跨节点聚合 --> 各节点先聚合再汇总
    |
    +-- 数据倾斜?
    |     +-- 检测 --> 各节点行数/数据量差异
    |     +-- 治理 --> 换分片键 / 拆分大键值
    |
    +-- 输出: 分片方案 + JOIN策略 + 扩容路线
```

## 步骤1：集群与数据量评估

```sql
-- ========== DM MPP集群节点信息 ==========
-- 查询MPP集群节点
SELECT * FROM V$MPP_CFG;
-- 查看节点数、EP名称、IP、端口

-- 查询当前节点
SELECT * FROM V$INSTANCE;

-- ========== 目标表数据量评估 ==========
-- 表行数与大小
SELECT
    TABLESPACE_NAME,
    TABLE_NAME,
    NUM_ROWS,
    BLOCKS * 8 / 1024 AS SIZE_MB
  FROM USER_TABLES
 WHERE TABLE_NAME = 'YOURTABLE';

-- 查询实际行数（大表可能耗时）
SELECT COUNT(*) AS TOTAL_ROWS FROM YOURTABLE;

-- ========== 分片键分布分析 ==========
-- 候选键1: user_id 分布分析
SELECT
    COUNT(DISTINCT user_id) AS distinct_keys,
    COUNT(*) AS total_rows,
    COUNT(*) * 1.0 / COUNT(DISTINCT user_id) AS avg_rows_per_key,
    MAX(cnt) AS max_rows_per_key,
    MIN(cnt) AS min_rows_per_key
  FROM (
    SELECT user_id, COUNT(*) AS cnt
      FROM YOURTABLE
     GROUP BY user_id
  ) t;

-- 分桶分析（检查数据倾斜，假设8节点MPP）
SELECT
    MOD(user_id, 8) AS node_bucket,
    COUNT(*) AS row_count,
    COUNT(DISTINCT user_id) AS distinct_keys
  FROM YOURTABLE
 GROUP BY MOD(user_id, 8)
 ORDER BY node_bucket;
-- 理想状态: 各bucket行数接近，差异<10%

-- 候选键2: create_time 时间分布
SELECT
    YEAR(create_time) AS yr,
    MONTH(create_time) AS mo,
    COUNT(*) AS row_count
  FROM YOURTABLE
 GROUP BY YEAR(create_time), MONTH(create_time)
 ORDER BY yr, mo;
```

## 步骤2：分片策略设计

```sql
-- ============================================================
-- DM MPP分片策略对比
-- ============================================================

-- 策略1: HASH分布（推荐，分布均匀）
-- 适用: 高基数键、等值查询为主
-- 优点: 分布均匀、无热点
-- 缺点: 范围查询需扫描所有节点
-- 建表语句（仅产出方案，不执行）:
-- 回滚: ALTER TABLE YOURTABLE DISTRIBUTED BY RANDOM;
-- CREATE TABLE YOURTABLE (
--     id BIGINT NOT NULL,
--     user_id BIGINT NOT NULL,
--     order_date DATE,
--     amount DECIMAL(18,2)
-- )
-- DISTRIBUTED BY HASH(user_id);
-- -- 哈希到各EP节点，DM自动根据HASH值分配

-- 策略2: RANGE分布（时间序列适用）
-- 适用: 时间序列数据、范围查询多
-- 优点: 范围查询高效（分区裁剪）、易于归档
-- 缺点: 易产生热点（最新分片写集中）
-- CREATE TABLE YOURTABLE (
--     id BIGINT NOT NULL,
--     user_id BIGINT NOT NULL,
--     create_time DATE
-- )
-- DISTRIBUTED BY RANGE(create_time) (
--     VALUES LESS THAN ('2026-01-01') ON EP0,
--     VALUES LESS THAN ('2026-04-01') ON EP1,
--     VALUES LESS THAN ('2026-07-01') ON EP2,
--     VALUES LESS THAN ('2026-10-01') ON EP3,
--     VALUES LESS THAN (MAXVALUE) ON EP4
-- );

-- 策略3: LIST分布（区域/租户隔离）
-- 适用: 按区域、租户、部门等离散值分布
-- 优点: 数据物理隔离、按区域查询高效
-- 缺点: 需预先知道键值分布，大键值可能倾斜
-- CREATE TABLE YOURTABLE (
--     id BIGINT NOT NULL,
--     region_id INT NOT NULL,
--     data VARCHAR(200)
-- )
-- DISTRIBUTED BY LIST(region_id) (
--     VALUES(1,2,3) ON EP0,  -- 华北
--     VALUES(4,5,6) ON EP1,  -- 华东
--     VALUES(7,8,9) ON EP2,  -- 华南
--     VALUES(DEFAULT) ON EP3  -- 其他
-- );

-- 策略4: 复制表（小维表）
-- 适用: 小表（如地区表、字典表）、频繁JOIN
-- 优点: 全节点冗余，JOIN无需数据移动
-- 缺点: 占用各节点存储，更新需广播
-- CREATE TABLE DIM_REGION (
--     region_id INT PRIMARY KEY,
--     region_name VARCHAR(50)
-- )
-- DUPLICATED;  -- 复制表，全节点存储完整副本
```

## 步骤3：分片键选择评分

```sql
-- ========== 分片键选择评分矩阵 ==========
-- 对每个候选键从5个维度评分（1-5分）

-- 维度1: 分布均匀性（各节点数据量差异<10%为5分）
-- 维度2: 查询路由命中率（高频查询是否携带该键）
-- 维度3: 写入分散度（避免单节点写热点）
-- 维度4: JOIN友好度（关联表是否可Colocate）
-- 维度5: 扩容友好度（扩容时数据迁移量）

-- 查询高频查询模式
SELECT
    SQL_TEXT,
    EXECUTIONS,
    BUFFER_GETS,
    ELAPSED_TIME / 1000 AS ELAPSED_MS
  FROM V$SQL
 WHERE SQL_TEXT LIKE '%YOURTABLE%'
   AND SQL_TEXT NOT LIKE '%V$SQL%'
 ORDER BY EXECUTIONS DESC
 FETCH FIRST 20 ROWS ONLY;

-- 评分示例:
-- | 候选键       | 均匀性 | 路由命中 | 写入分散 | JOIN友好 | 扩容友好 | 总分 |
-- |-------------|--------|----------|----------|----------|----------|------|
-- | user_id     |   5    |    5     |    4     |    5     |    3     |  22  |
-- | order_id    |   5    |    3     |    5     |    2     |    4     |  19  |
-- | create_time |   3    |    4     |    2     |    1     |    5     |  15  |
-- | region_id   |   2    |    3     |    3     |    4     |    4     |  16  |
```

## 步骤4：跨节点JOIN评估

```sql
-- ============================================================
-- 跨节点JOIN策略设计
-- ============================================================

-- JOIN类型1: Colocate JOIN（最优，无数据移动）
-- 前提: 两个表使用相同的分片键和分片策略
-- 示例: Orders(user_id HASH分布) JOIN OrderItems(user_id HASH分布)
-- --> 相同user_id的数据在同一EP节点，JOIN无需移动数据
-- 要求: 关联表的分片键必须一致

-- JOIN类型2: 广播JOIN（小表广播）
-- 适用: 大表JOIN小表（小表<100MB）
-- 小表(复制表或动态广播)与大表(分片表)JOIN
-- --> 小表数据广播到所有节点，各节点本地JOIN
-- DIM_REGION(复制表) JOIN Orders(HASH分布) --> 无数据移动

-- JOIN类型3: 重分布JOIN（最差，需数据移动）
-- 适用: 两个大表不同分片键JOIN
-- --> 运行时按JOIN键重分布数据到各节点
-- 性能影响: 大量网络传输，性能最差
-- 优化: 尽量改为Colocate JOIN

-- 评估当前表的分布与JOIN模式
SELECT
    TABLE_NAME,
    PARTITIONING_TYPE,   -- HASH/RANGE/LIST/NONE
    PARTITION_COUNT
  FROM USER_PART_TABLES
 WHERE TABLE_NAME IN ('ORDERS', 'ORDERITEMS', 'USERS');

-- JOIN优化建议:
-- 1. Orders和OrderItems应使用相同分片键(user_id) → Colocate JOIN
-- 2. DIM表(地区/字典)设为复制表 → 广播JOIN
-- 3. 无法Colocate的大表JOIN → 考虑物化视图预计算
-- 4. 聚合查询 → 各节点先本地聚合，再汇总(CO_LOCATE JOIN)
```

## 步骤5：数据倾斜检测与治理

```sql
-- ========== 数据倾斜检测 ==========

-- 1. 各节点数据量分布（HASH分布时）
-- 通过DBMS_LOB或系统视图检查各EP节点数据分布
SELECT
    EP_NAME,
    TABLE_NAME,
    ROW_COUNT,
    SIZE_MB
  FROM V$MPP_TABLE_STAT
 WHERE TABLE_NAME = 'YOURTABLE'
 ORDER BY ROW_COUNT DESC;

-- 2. 分片键热点值检测
SELECT
    user_id,
    COUNT(*) AS row_count,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM YOURTABLE), 2) AS pct
  FROM YOURTABLE
 GROUP BY user_id
 ORDER BY row_count DESC
 FETCH FIRST 20 ROWS ONLY;
-- 单个user_id占比>5%视为热点

-- ========== 数据倾斜治理方案 ==========

-- 方案1: 更换分片键
-- 如果user_id存在热点，考虑使用order_id或其他高基数键
-- ALTER TABLE YOURTABLE DISTRIBUTED BY HASH(order_id);

-- 方案2: 复合分片键
-- 使用(user_id, order_id)组合，打散热点
-- ALTER TABLE YOURTABLE DISTRIBUTED BY HASH(user_id, order_id);

-- 方案3: 大键值拆分
-- 对超大user_id的数据进行水平拆分到不同节点
-- 适用于: 少数超级用户导致倾斜

-- 方案4: 范围+哈希组合
-- 先按时间范围分片，再在时间片内按用户哈希
-- 适用于: 时间序列+用户维度的场景
```

## 步骤6：扩容路线规划

```text
DM MPP扩容策略:

  策略1: 翻倍扩容（8节点→16节点）
    - HASH分布: 需rehash所有数据，迁移量约50%
    - 优点: 扩容后分布均匀
    - 缺点: 迁移数据量大，需停机或在线迁移

  策略2: 增加EP节点+重分布
    - 新增EP节点后执行数据重分布
    - SP_REDISTRIBUTE_TABLE存储过程重分布表
    - 优点: 灵活扩容
    - 缺点: 重分布期间性能下降

  策略3: 范围分片扩容（时间序列）
    - 新增时间范围分片到新节点
    - 旧数据不动，仅新数据写入新节点
    - 优点: 无需迁移历史数据
    - 缺点: 仅适合范围分片

扩容步骤（参考）:
  1. 新增EP节点到MPP配置
  2. 更新dmpp.ini配置
  3. 重启集群加载新配置
  4. 逐表执行数据重分布
  5. 验证数据完整性
  6. 更新应用连接配置
```

## 输出格式

```
=== DM MPP 分片方案：YOURTABLE ===
集群节点数: 8 EP
推荐分片键: user_id（分布均匀、查询必带、JOIN友好）
分片策略: HASH分布（MOD(user_id, 8) → 8节点均匀分布）
倾斜检测: 各节点行数差异<5%（无倾斜）
JOIN策略:
  - Orders ↔ OrderItems: Colocate JOIN（同分片键user_id）
  - Orders ↔ DIM_REGION: 广播JOIN（DIM_REGION为复制表）
  - Orders ↔ Users: 重分布JOIN（建议Users也按user_id分片）
扩容路线: 8→16节点翻倍扩容，迁移量50%
复制表清单: DIM_REGION, DIM_CATEGORY（全节点冗余）
```
