---
name: "db-kingbase-index-design"
description: "Kingbase索引设计与创建技能。设计B-tree/GIN/BRIN/Hash索引、部分索引、表达式索引，CREATE INDEX CONCURRENTLY在线创建，支持不可见索引测试与回滚。注意使用sys_前缀系统视图。适用场景：日常运维与故障排查中对应场景的查询/分析与方案输出。禁用场景：仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据"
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
safe_level: "modify"
author: "出厂预置"
update_time: 2026-08-15
---

# Kingbase 索引设计与创建

## 一、索引类型选型矩阵

| 索引类型 | 适用场景 | 支持操作 | 存储效率 | 创建速度 | 维护成本 |
|---------|---------|---------|---------|---------|---------|
| B-tree | 等值/范围/排序 | =,<,>,BETWEEN,IN,IS NULL | 中 | 中 | 中 |
| Hash | 仅等值查询 | = | 高 | 快 | 低 |
| GIN | JSONB/数组/全文检索 | @>,?,tsvector | 低 | 慢 | 高 |
| GiST | 地理空间/范围/排除约束 | &&,<,<@ | 中 | 中 | 中 |
| BRIN | 大表有序列(时间序列) | =,<,> | 极高 | 极快 | 极低 |
| SP-GiST | 非平衡数据结构(IP/树) | =,<,> | 中 | 中 | 中 |

## 二、查询模式分析与索引设计

### 2.1 查询模式识别

```sql
-- 使用sys_stat_statements分析慢查询（使用sys_前缀视图）
SELECT query,
       calls,
       total_exec_time,
       mean_exec_time,
       rows,
       shared_blks_hit,
       shared_blks_read
FROM sys_stat_statements
ORDER BY total_exec_time DESC
LIMIT 20;

-- 查看当前活跃查询
SELECT pid, query, state, wait_event,
       now() - query_start AS duration
FROM sys_stat_activity
WHERE state = 'active'
  AND now() - query_start > interval '1 second'
ORDER BY duration DESC;
```

### 2.2 索引设计原则

| 原则 | 说明 |
|------|------|
| 选择性优先 | 选择性高的列放联合索引前面 |
| 覆盖索引 | 索引包含查询所需所有列，避免回表 |
| 最左前缀 | 联合索引按最左前缀匹配 |
| 避免过度索引 | 每个索引增加写入开销 |
| 部分索引 | 仅索引满足条件的行，节省空间 |
| 表达式索引 | 对函数/表达式查询建索引 |

## 三、索引创建方案

### 3.1 B-tree 索引（最常用）

```sql
-- 单列索引
CREATE INDEX CONCURRENTLY idx_orders_user_id ON orders(user_id);

-- 联合索引（选择性高的列在前）
CREATE INDEX CONCURRENTLY idx_orders_user_date
    ON orders(user_id, order_date DESC);

-- 覆盖索引（INCLUDE避免回表）
CREATE INDEX CONCURRENTLY idx_orders_covering
    ON orders(user_id) INCLUDE (order_date, total_amount, status);

-- 唯一索引
CREATE UNIQUE INDEX CONCURRENTLY idx_orders_order_no ON orders(order_no);
```

### 3.2 GIN 索引（JSONB/全文检索）

```sql
-- JSONB GIN索引
CREATE INDEX CONCURRENTLY idx_products_attributes
    ON products USING gin(attributes);

-- JSONB路径表达式索引（针对特定路径优化）
CREATE INDEX CONCURRENTLY idx_products_brand
    ON products USING btree((attributes->>'brand'));

-- 全文检索GIN索引
CREATE INDEX CONCURRENTLY idx_products_search
    ON products USING gin(to_tsvector('simple', product_name || ' ' || COALESCE(description, '')));

-- 数组GIN索引
CREATE INDEX CONCURRENTLY idx_tags
    ON articles USING gin(tags);
```

### 3.3 BRIN 索引（大表时间序列）

```sql
-- 大表时间列BRIN索引（极低存储开销）
CREATE INDEX CONCURRENTLY idx_logs_created_brin
    ON logs USING brin(created_at)
    WITH (pages_per_range = 128);

-- 自增ID列BRIN索引
CREATE INDEX CONCURRENTLY idx_logs_id_brin
    ON logs USING brin(id);
```

### 3.4 部分索引

```sql
-- 仅索引活跃订单（节省空间）
CREATE INDEX CONCURRENTLY idx_active_orders
    ON orders(user_id, order_date)
    WHERE status = 'active';

-- 仅索引未删除记录
CREATE INDEX CONCURRENTLY idx_products_active
    ON products(category_id)
    WHERE deleted_at IS NULL;
```

### 3.5 表达式索引

```sql
-- 大小写不敏感查询
CREATE INDEX CONCURRENTLY idx_customers_email_lower
    ON customers(LOWER(email));

-- 日期提取索引
CREATE INDEX CONCURRENTLY idx_orders_date
    ON orders((order_date::date));

-- 函数索引
CREATE INDEX CONCURRENTLY idx_products_name_reverse
    ON products(reverse(product_name));
```

## 四、不可见索引（A/B测试）

```sql
-- 创建不可见索引（不影响查询计划，仅测试用）
-- Kingbase V8R6+/V9支持
CREATE INDEX CONCURRENTLY idx_test_order_status
    ON orders(status) WHERE status = 'cancelled';

-- 设置为不可见（使索引对优化器不可见）
ALTER INDEX idx_test_order_status SET (visibility = 'invisible');

-- 验证索引不影响查询计划
EXPLAIN SELECT * FROM orders WHERE status = 'cancelled';

-- 确认安全后设为可见
ALTER INDEX idx_test_order_status SET (visibility = 'visible');

-- 确认优化器使用了索引
EXPLAIN ANALYZE SELECT * FROM orders WHERE status = 'cancelled';
```

## 五、索引创建前检查

```sql
-- 1. 检查表大小（评估创建时间）
SELECT sys_size_pretty(sys_table_size('orders')) AS table_size,
       sys_size_pretty(sys_indexes_size('orders')) AS index_size,
       (SELECT reltuples::bigint FROM sys_class WHERE relname = 'orders') AS row_estimate;

-- 2. 检查现有索引（避免重复）
SELECT schemaname, tablename, indexname, indexdef
FROM sys_indexes
WHERE tablename = 'orders'
ORDER BY indexname;

-- 3. 检查未使用的索引
SELECT schemaname, relname AS table_name, indexrelname AS index_name,
       idx_scan AS scan_count, idx_tup_read, idx_tup_fetch,
       sys_size_pretty(sys_relation_size(indexrelid)) AS index_size
FROM sys_stat_user_indexes
WHERE schemaname NOT IN ('sys_catalog', 'information_schema')
ORDER BY idx_scan ASC, sys_relation_size(indexrelid) DESC;

-- 4. 检查索引膨胀
SELECT schemaname, tablename, indexname,
       sys_size_pretty(sys_relation_size(indexrelid)) AS index_size,
       idx_scan
FROM sys_stat_user_indexes
WHERE schemaname NOT IN ('sys_catalog', 'information_schema')
  AND idx_scan = 0
ORDER BY sys_relation_size(indexrelid) DESC;
```

## 六、索引创建后验证

```sql
-- 1. 验证索引存在
SELECT indexname, indexdef
FROM sys_indexes
WHERE tablename = 'orders'
  AND indexname = 'idx_orders_user_date';

-- 2. 验证查询使用索引
EXPLAIN ANALYZE
SELECT * FROM orders
WHERE user_id = 10086
ORDER BY order_date DESC
LIMIT 10;

-- 3. 验证索引大小
SELECT sys_size_pretty(sys_relation_size('idx_orders_user_date')) AS index_size;

-- 4. 监控索引使用率（创建后运行一段时间）
SELECT schemaname, relname, indexrelname,
       idx_scan, idx_tup_read, idx_tup_fetch
FROM sys_stat_user_indexes
WHERE indexrelname = 'idx_orders_user_date';
```

## 七、回滚方案

```sql
-- 回滚方案1：删除不需要的索引
DROP INDEX CONCURRENTLY idx_test_order_status;

-- 回滚方案2：不可见索引（保留但不使用）
ALTER INDEX idx_test_order_status SET (visibility = 'invisible');

-- 回滚方案3：删除前确认无依赖
-- 检查是否有约束依赖该索引
SELECT conname, contype, conindid::regclass AS index_name
FROM sys_constraint
WHERE conindid = 'idx_orders_order_no'::regclass;

-- 安全删除
DROP INDEX CONCURRENTLY IF EXISTS idx_test_order_status;
```

## 八、CREATE INDEX CONCURRENTLY 注意事项

```sql
-- CONCURRENTLY创建索引不阻塞写入，但有以下限制：
-- 1. 不能在事务块中使用
-- 2. 创建时间更长（需两次扫描）
-- 3. 创建失败后索引变为INVALID状态，需手动删除重建
-- 4. 不能同时创建多个CONCURRENTLY索引

-- 检查是否有INVALID索引
SELECT schemaname, tablename, indexname
FROM sys_indexes
WHERE schemaname NOT IN ('sys_catalog', 'information_schema')
  AND indisvalid = false;

-- 清理INVALID索引
DROP INDEX CONCURRENTLY idx_invalid_index;
```

## 九、大表索引创建建议

| 表大小 | 建议方式 | 预估时间 | 说明 |
|--------|---------|---------|------|
| <1GB | CREATE INDEX | 秒级 | 直接创建 |
| 1-10GB | CREATE INDEX CONCURRENTLY | 分钟级 | 在线创建 |
| 10-100GB | CREATE INDEX CONCURRENTLY + 低峰期 | 分钟-小时级 | 在线+低峰 |
| >100GB | 分批+维护窗口 | 小时级 | 考虑分区表 |
