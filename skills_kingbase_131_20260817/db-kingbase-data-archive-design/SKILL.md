---
name: "db-kingbase-data-archive-design"
description: "Kingbase数据归档与冷热分离方案设计技能。核心能力：设计归档策略（定时/触发式）、分区交换归档（DETACH PARTITION）、冷热分层存储、大表瘦身路线，评估对查询与备份的影响。适用场景：历史订单/日志等大表膨胀、查询变慢、备份窗口过长、需冷热分离。禁用场景：不执行DELETE/PURGE/分区交换等写操作、不删除业务数据。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "target_table"
    type: "string"
    required: false
    default: ""
    desc: "目标表名（schema.table）"
  - name: "archive_strategy"
    type: "string"
    required: false
    default: "partition"
    desc: "归档策略：partition/delete/trigger/all"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 数据归档与冷热分离方案设计

> 设计数据归档与冷热分离方案，覆盖归档策略选择、分区交换归档、冷热分层存储、大表瘦身路线，评估对查询与备份的影响。仅产出方案与操作步骤草案，不执行写操作。

---

## 一、归档方案推理框架

```
大表膨胀问题
        |
    分析表特征
    /           \
  分区表         非分区表
  |             |
分区交换归档    评估是否转分区表
  |             |
DETACH PARTITION  方案A: 转分区表+归档
  |             方案B: 定时DELETE+LIMIT
归档到冷表       方案C: 触发器自动归档
  |             |
冷热分层存储    评估备份/查询影响
  |             |
输出归档方案   输出回滚方案
```

### 1.1 归档策略对比矩阵

| 策略 | 适用场景 | 优点 | 缺点 | 备份影响 |
|------|----------|------|------|----------|
| 分区交换归档 | 已有分区表 | 毫秒级切换，不影响业务 | 需预先分区 | 减小热表 |
| 定时DELETE | 非分区表 | 简单直接 | 锁表风险，产生WAL | 减小热表 |
| 触发器归档 | 实时归档需求 | 实时自动 | 写入性能影响 | 不变 |
| COPY导出+TRUNCATE | 全量归档 | 快速归档 | 需停写窗口 | 减小热表 |
| 逻辑复制归档 | 在线不停服 | 无锁 | 需额外实例 | 不变 |

---

## 二、分区交换归档方案

### 2.1 适用条件检查

```sql
-- 检查表是否为分区表
SELECT
    c.relname AS table_name,
    c.relkind,
    p.partstrat AS partition_strategy,
    count(*) AS partition_count
FROM sys_class c
JOIN sys_partitioned_table p ON p.partrelid = c.oid
WHERE c.relname = '{target_table}'
GROUP BY c.relname, c.relkind, p.partstrat;

-- 检查分区详情
SELECT
    parent.relname AS parent_table,
    child.relname AS partition_name,
    sys_get_expr(c.relpartbound, c.oid) AS partition_bound
FROM sys_inherits i
JOIN sys_class parent ON parent.oid = i.inhparent
JOIN sys_class c ON c.oid = i.inhrelid
JOIN sys_class child ON child.oid = i.inhrelid
WHERE parent.relname = '{target_table}'
ORDER BY child.relname;

-- 检查分区表大小分布
SELECT
    child.relname AS partition_name,
    sys_size_pretty(sys_relation_size(child.oid)) AS partition_size,
    sys_size_pretty(sys_total_relation_size(child.oid)) AS total_size
FROM sys_inherits i
JOIN sys_class parent ON parent.oid = i.inhparent
JOIN sys_class child ON child.oid = i.inhrelid
WHERE parent.relname = '{target_table}'
ORDER BY sys_total_relation_size(child.oid) DESC;
```

### 2.2 分区交换归档步骤

```sql
-- 方案：将旧分区DETACH后归档到归档表

-- 步骤1：创建归档表（结构与分区表一致）
CREATE TABLE {target_table}_archive (LIKE {target_table} INCLUDING ALL);

-- 步骤2：DETACH旧分区（仅几毫秒，不影响业务）
ALTER TABLE {target_table}
    DETACH PARTITION {partition_name};

-- 步骤3：将DETACH的分区挂载到归档表
ALTER TABLE {target_table}_archive
    ATTACH PARTITION {partition_name} FOR VALUES ...

-- 回滚方案：将分区重新ATTACH回原表
-- ALTER TABLE {target_table}_archive DETACH PARTITION {partition_name};
-- ALTER TABLE {target_table} ATTACH PARTITION {partition_name} FOR VALUES ...
```

---

## 三、定时DELETE归档方案（非分区表）

```sql
-- 方案：定时批量删除历史数据（带LIMIT，低峰期执行）

-- 步骤1：评估待归档数据量
SELECT count(*) AS to_archive_count
FROM {target_table}
WHERE created_at < now() - interval '1 year';

-- 步骤2：创建归档表
CREATE TABLE {target_table}_archive AS
SELECT * FROM {target_table} WHERE 1=0;

-- 步骤3：批量COPY到归档表
INSERT INTO {target_table}_archive
SELECT * FROM {target_table}
WHERE created_at < now() - interval '1 year'
AND id BETWEEN {start_id} AND {end_id};

-- 步骤4：批量DELETE（带LIMIT，分批执行）
DELETE FROM {target_table}
WHERE id IN (
    SELECT id FROM {target_table}
    WHERE created_at < now() - interval '1 year'
    LIMIT 10000
);

-- 步骤5：VACUUM释放空间
VACUUM {target_table};

-- 回滚：从归档表恢复数据
-- INSERT INTO {target_table} SELECT * FROM {target_table}_archive WHERE ...;
```

---

## 四、冷热分层存储方案

```
热数据（近3个月） → Kingbase主库（SSD存储）
      ↓
温数据（3-12个月） → Kingbase备库或独立实例（HDD存储）
      ↓
冷数据（>12个月） → 归档库/对象存储（压缩存储）
```

### 分层存储评估

| 层级 | 存储介质 | 查询性能 | 存储成本 | 访问频率 |
|------|----------|----------|----------|----------|
| 热数据 | NVMe SSD | <10ms | 高 | 高频 |
| 温数据 | SATA SSD | <100ms | 中 | 中频 |
| 冷数据 | HDD | 秒级 | 低 | 低频 |
| 归档 | 对象存储 | 分钟级 | 极低 | 极低频 |

---

## 五、归档影响评估

```sql
-- 评估归档对查询的影响
-- 检查表大小
SELECT
    relname,
    n_live_tup AS row_count,
    sys_size_pretty(sys_total_relation_size(relid)) AS total_size
FROM sys_stat_user_tables
WHERE relname = '{target_table}';

-- 检查索引膨胀情况
SELECT
    schemaname,
    relname,
    indexrelname,
    idx_scan,
    sys_size_pretty(sys_relation_size(indexrelid)) AS index_size
FROM sys_stat_user_indexes
WHERE relname = '{target_table}'
ORDER BY sys_relation_size(indexrelid) DESC;

-- 评估备份窗口影响
SELECT
    schemaname,
    relname,
    n_live_tup,
    sys_size_pretty(sys_total_relation_size(relid)) AS total_size
FROM sys_stat_user_tables
WHERE n_live_tup > 1000000
ORDER BY sys_total_relation_size(relid) DESC
LIMIT 10;
```

---

## 六、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-data-archive-design:
- "数据归档" / "冷热分离" / "历史数据归档"
- "大表瘦身" / "表太大" / "表膨胀"
- "分区归档" / "DETACH PARTITION"
- "备份太慢" / "查询变慢" / "历史数据清理"
```
