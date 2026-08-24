---
name: "db-mysql-partition-manage"
description: "MySQL分区表管理技能（可控轻量变更）。核心能力：分区创建/删除/拆分/合并/交换、分区裁剪分析、分区维护（时间序列分区轮转）、子分区策略评估、分区表性能诊断。适用场景：大表分区管理、历史数据归档（EXCHANGE PARTITION）、分区性能优化、时间序列分区轮转。禁用场景：不执行DROP TABLE、不执行跨分区大批量数据迁移、变更前必须确认备份。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "table_name"
    type: "string"
    required: true
    default: ""
    desc: "目标分区表名（如orders或db.orders）"
  - name: "action"
    type: "string"
    required: true
    default: ""
    desc: "操作类型：analyze/add/drop/split/merge/exchange/reorganize/maintain"
  - name: "partition_spec"
    type: "string"
    required: false
    default: ""
    desc: "分区规格（如RANGE COLUMNS(created_at)或分区名p202401）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 分区表管理

> 对MySQL分区表执行创建/删除/拆分/合并/交换/维护操作，含分区裁剪分析与性能诊断。可控轻量变更，内置变更前检查与回滚方案。

## 核心能力
- 分区策略评估与创建（RANGE/LIST/HASH/KEY/COLUMNS）
- 分区维护操作（ADD/DROP/SPLIT/MERGE/REORGANIZE/EXCHANGE/TRUNCATE）
- 分区裁剪（Partition Pruning）分析与优化建议
- 时间序列分区轮转方案（自动添加新分区、清理旧分区）
- 分区表性能诊断与查询路由分析

## 适用场景
- 大表分区管理（时间维度/范围维度/列表维度）
- 历史数据归档（EXCHANGE PARTITION 实现秒级归档）
- 分区性能优化（裁剪失效诊断、热点分区排查）
- 时间序列分区轮转（月度/日度分区自动维护）

## 禁用场景 / 安全边界
- 不执行DROP TABLE、不执行跨分区大批量数据迁移
- EXCHANGE PARTITION前必须确认目标表结构一致且非空检查
- 变更前必须备份表结构（SHOW CREATE TABLE）
- 大表分区操作建议在低峰期执行

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 表是否存在分区 | `SHOW CREATE TABLE <table>;` | 确认PARTITION BY子句 |
| 分区列表 | `SELECT * FROM INFORMATION_SCHEMA.PARTITIONS WHERE TABLE_NAME='<table>';` | 获取当前分区状态 |
| 分区方法 | `SELECT PARTITION_METHOD, PARTITION_EXPRESSION FROM INFORMATION_SCHEMA.PART_TABLES WHERE TABLE_NAME='<table>';` | 确认分区类型 |
| 表行数估算 | `SELECT table_rows FROM INFORMATION_SCHEMA.TABLES WHERE table_name='<table>';` | 评估操作影响 |
| 锁情况 | `SHOW PROCESSLIST;` | 确认无长事务持有锁 |

## 分区策略选型参考

| 分区类型 | 适用场景 | 优势 | 限制 |
|----------|----------|------|------|
| RANGE COLUMNS | 时间序列、范围查询 | 裁剪效率高，支持多列 | 分区键必须包含在主键中 |
| LIST COLUMNS | 枚举值分区（如地区） | 灵活分区值映射 | 需预知所有分区值 |
| HASH | 均匀分布写入 | 自动分布，无需手动管理 | 范围查询无法裁剪 |
| KEY | 均匀分布（非整数列） | 支持多种数据类型 | 同HASH |
| RANGE | 整数范围（已不推荐） | 兼容旧版 | 推荐用RANGE COLUMNS替代 |

## 操作命令

### 1. 分区裁剪分析（analyze）
```sql
-- 检查查询是否命中分区裁剪
EXPLAIN SELECT * FROM orders
WHERE created_at >= '2024-01-01' AND created_at < '2024-02-01';

-- 查看分区命中情况
EXPLAIN PARTITIONS SELECT * FROM orders
WHERE created_at >= '2024-01-01' AND created_at < '2024-02-01';

-- 查询分区定义与行数
SELECT PARTITION_NAME, PARTITION_DESCRIPTION, TABLE_ROWS,
       DATA_LENGTH, INDEX_LENGTH
FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_NAME = 'orders' AND TABLE_SCHEMA = DATABASE()
ORDER BY PARTITION_ORDINAL_POSITION;
```

### 2. 添加分区（add）
```sql
-- RANGE COLUMNS 添加新分区（时间序列）
ALTER TABLE orders ADD PARTITION (
  PARTITION p202403 VALUES LESS THAN ('2024-04-01')
);

-- 需要MAXVALUE分区时先REORGANIZE
ALTER TABLE orders REORGANIZE PARTITION p_max INTO (
  PARTITION p202403 VALUES LESS THAN ('2024-04-01'),
  PARTITION p_max VALUES LESS THAN (MAXVALUE)
);
```
**回滚**: `ALTER TABLE orders DROP PARTITION p202403;`

### 3. 删除分区（drop）
```sql
-- 删除指定分区（含数据，不可恢复！）
ALTER TABLE orders DROP PARTITION p202301;

-- 安全做法：先EXCHANGE归档再DROP
ALTER TABLE orders EXCHANGE PARTITION p202301 WITH TABLE orders_archive_p202301;
ALTER TABLE orders DROP PARTITION p202301;
```
**回滚**: 需从归档表恢复，`ALTER TABLE orders ADD PARTITION (...)` 后导入数据

### 4. 分区交换（exchange）— 秒级归档
```sql
-- 前置检查：目标表必须与分区表结构完全一致
-- 目标表必须为非分区表，且不能有外键约束

-- 步骤1：创建归档表（结构与分区表一致）
CREATE TABLE orders_archive_p202301 LIKE orders;
ALTER TABLE orders_archive_p202301 REMOVE PARTITIONING;

-- 步骤2：交换分区数据
ALTER TABLE orders EXCHANGE PARTITION p202301 WITH TABLE orders_archive_p202301;

-- 步骤3：验证数据完整性
SELECT COUNT(*) FROM orders_archive_p202301;
SELECT PARTITION_NAME, TABLE_ROWS FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_NAME='orders' AND PARTITION_NAME='p202301';
```
**回滚**: `ALTER TABLE orders EXCHANGE PARTITION p202301 WITH TABLE orders_archive_p202301;`（交换可逆）

### 5. 分区拆分（split）
```sql
-- 将一个大分区拆分为多个小分区
ALTER TABLE orders REORGANIZE PARTITION p2024q1 INTO (
  PARTITION p202401 VALUES LESS THAN ('2024-02-01'),
  PARTITION p202402 VALUES LESS THAN ('2024-03-01'),
  PARTITION p202403 VALUES LESS THAN ('2024-04-01')
);
```
**回滚**: `ALTER TABLE orders REORGANIZE PARTITION p202401,p202402,p202403 INTO (PARTITION p2024q1 VALUES LESS THAN ('2024-04-01'));`

### 6. 分区合并（merge）
```sql
-- 将多个相邻分区合并为一个
ALTER TABLE orders REORGANIZE PARTITION p202401, p202402, p202403 INTO (
  PARTITION p2024q1 VALUES LESS THAN ('2024-04-01')
);
```

### 7. 时间序列分区轮转（maintain）
```sql
-- 自动添加未来分区 + 清理过期分区
-- 建议通过事件调度器或外部脚本定期执行

-- 添加未来3个月的分区
ALTER TABLE orders ADD PARTITION (
  PARTITION p202404 VALUES LESS THAN ('2024-05-01'),
  PARTITION p202405 VALUES LESS THAN ('2024-06-01'),
  PARTITION p202406 VALUES LESS THAN ('2024-07-01')
);

-- 清理超过保留期的分区（先归档再删除）
ALTER TABLE orders EXCHANGE PARTITION p202301 WITH TABLE orders_archive_p202301;
ALTER TABLE orders DROP PARTITION p202301;
```

## 分区裁剪优化建议

| 场景 | 问题 | 建议 |
|------|------|------|
| 查询未命中裁剪 | WHERE条件未包含分区键 | 确保查询条件包含分区列 |
| 函数导致裁剪失效 | WHERE YEAR(created_at)=2024 | 改为范围查询: created_at >= '2024-01-01' AND created_at < '2025-01-01' |
| 全分区扫描 | SELECT无WHERE条件 | 按需查询，避免全分区扫描 |
| 子分区未裁剪 | 子分区键未在查询条件中 | 评估是否需要子分区 |

## 变更后验证
```sql
-- 验证分区结构
SELECT PARTITION_NAME, PARTITION_METHOD, PARTITION_EXPRESSION,
       PARTITION_DESCRIPTION, TABLE_ROWS, DATA_LENGTH
FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_NAME = '<table>' AND TABLE_SCHEMA = DATABASE()
ORDER BY PARTITION_ORDINAL_POSITION;

-- 验证表完整性
CHECK TABLE <table>;

-- 验证查询裁剪
EXPLAIN PARTITIONS SELECT * FROM <table> WHERE <partition_key_condition>;
```

## 异常处理
- 分区键不满足唯一索引要求：MySQL要求分区键必须包含在所有唯一索引中，需调整索引策略
- 分区数超过限制：MySQL 8.0+支持8192个分区，但仍建议控制分区数量
- 分区操作锁表：大表分区操作可能长时间持有MDL锁，建议低峰期执行
- EXCHANGE失败：检查目标表是否有外键、触发器、自增列不一致
