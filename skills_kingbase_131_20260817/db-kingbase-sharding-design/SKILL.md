---
name: "db-kingbase-sharding-design"
description: "Kingbase分库分表方案设计技能（只读方案）。核心能力：设计Citus/Pgpool-II/plProxy分片方案，覆盖分片键选择（范围/哈希/一致性哈希）、路由规则、跨片查询、扩容迁移路线。适用场景：单表超千万/亿级、写入瓶颈、水平扩展规划。禁用场景：不实际部署分片集群，仅产出设计方案。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "数据库名称（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 分库分表方案设计

## 1. 技能概述

本技能用于Kingbase数据库的分库分表方案设计，覆盖分片策略选择、分片键设计、路由规则、跨片查询方案与扩容路线。

## 2. 分片方案对比

| 方案 | 适用场景 | 优点 | 缺点 |
|------|----------|------|------|
| Citus | HTAP/大规模 | 原生集成、自动路由 | 商业版功能更多 |
| Pgpool-II | 中小规模 | 查询路由、负载均衡 | 并行能力有限 |
| plProxy | 精细控制 | 灵活路由 | 开发侵入性高 |
| 应用层分片 | 定制场景 | 完全可控 | 运维复杂 |

## 3. 分片键选择分析

### 3.1 分片键评估维度
```sql
-- 候选字段基数分析
SELECT COUNT(DISTINCT user_id) AS user_cardinality,
       COUNT(DISTINCT tenant_id) AS tenant_cardinality,
       COUNT(DISTINCT created_at::date) AS date_cardinality,
       COUNT(*) AS total_rows
FROM large_table;

-- 数据分布均匀性评估
SELECT user_id % 16 AS shard_id,
       COUNT(*) AS row_count,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS pct
FROM large_table
GROUP BY user_id % 16
ORDER BY shard_id;
```

### 3.2 分片键选择决策树
```
1. 是否有租户ID? → 是 → 按租户ID哈希分片
2. 是否有用户ID? → 是 → 按用户ID哈希分片
3. 是否时间序列? → 是 → 按时间范围分片
4. 是否多维度查询? → 是 → 组合分片键或二级索引
```

## 4. Citus分片方案

### 4.1 分片表创建
```sql
-- 创建分布式表
SELECT create_distributed_table('orders', 'user_id', shard_count := 32);

-- 创建引用表（广播表）
SELECT create_reference_table('dim_product');

-- 查看分片分布
SELECT table_name, shardid, shard_name, nodename, nodeport
FROM pg_dist_shard_placement
WHERE table_name = 'orders';
```

### 4.2 分片策略配置
```sql
-- 哈希分片
SELECT create_distributed_table('orders', 'user_id',
    distribution_column := 'user_id',
    distribution_type := 'hash',
    shard_count := 32,
    placement_count := 2  -- 每个分片2副本
);

-- 范围分片（适用于时间序列）
SELECT create_distributed_table('logs', 'created_at',
    distribution_column := 'created_at',
    distribution_type := 'range'
);
```

## 5. Pgpool-II查询路由方案

### 5.1 Pgpool-II配置
```ini
# pgpool.conf
backend_hostname0 = '192.168.1.10'
backend_port0 = 54321
backend_weight0 = 1
backend_data_directory0 = '/data/kingbase/data0'

backend_hostname1 = '192.168.1.11'
backend_port1 = 54321
backend_weight1 = 1
backend_data_directory1 = '/data/kingbase/data1'

# 并行查询
parallel_mode = on
enable_query_cache = on

# 负载均衡
load_balance_mode = on
```

## 6. 扩容迁移路线

### 阶段1: 单实例 → 读写分离
- 部署主从复制
- 接入PgBouncer连接池
- 读流量分流到备库

### 阶段2: 读写分离 → 垂直拆分
- 按业务域拆分独立库
- 跨库事务使用分布式事务

### 阶段3: 垂直拆分 → 水平分片
- 部署Citus集群
- 选择分片键
- 数据迁移与双写过渡

### 阶段4: 水平分片 → 多地域
- 跨地域分片部署
- 数据同步与一致性保障

## 7. 跨片查询方案

```sql
-- Citus分布式查询（自动并行）
SELECT user_id, SUM(amount) AS total
FROM orders
WHERE created_at >= '2026-01-01'
GROUP BY user_id
ORDER BY total DESC
LIMIT 100;

-- 跨片JOIN（引用表+分布式表）
SELECT o.user_id, o.amount, p.product_name
FROM orders o
JOIN dim_product p ON o.product_id = p.product_id
WHERE o.created_at >= '2026-01-01';

-- 使用子查询避免跨片JOIN
SELECT * FROM orders
WHERE user_id IN (
    SELECT user_id FROM user_tags WHERE tag = 'vip'
);
```
