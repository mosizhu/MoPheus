---
name: "db-kingbase-explain-analyze"
description: "Kingbase执行计划深度解读技能。核心能力：对SQL执行EXPLAIN/EXPLAIN ANALYZE并解读，覆盖成本模型（cost/rows）、访问路径（Seq Scan/Index Scan/Bitmap Scan）、连接方法（Nested Loop/Hash Join/Merge Join）、并行执行、实际统计信息（actual time/rows/loops/buffers）。适用场景：定位全表扫描/索引失效、解读慢查询执行计划、优化器统计信息偏差诊断。禁用场景：仅解读执行计划并产出优化建议，不创建索引、不修改SQL、不刷新统计信息、不执行任何写操作。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "sql_text"
    type: "string"
    required: true
    default: ""
    desc: "待解读执行计划的SQL语句"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-14
---

# Kingbase 执行计划深度解读

本技能执行 EXPLAIN / EXPLAIN ANALYZE 并深度解读执行计划，定位性能瓶颈并产出优化建议，仅解读、不执行任何写操作。

## 核心能力
- `EXPLAIN` 估算执行计划（cost/rows）解读
- `EXPLAIN ANALYZE` 实际执行统计（actual time/rows/loops/buffers）
- `EXPLAIN (ANALYZE, BUFFERS)` IO统计解读
- 访问路径（Seq Scan/Index Scan/Bitmap Heap Scan）解读
- 连接方法（Nested Loop/Hash Join/Merge Join）选择分析
- Oracle兼容模式下的执行计划差异分析

## 适用场景
- 定位 Seq Scan / 索引失效
- 解读慢查询执行计划
- 优化器统计信息偏差导致选错执行计划
- Oracle兼容模式SQL执行计划对比
- 对比不同写法的执行计划差异

## 禁用场景 / 安全边界
- 仅解读执行计划并产出优化建议
- 不创建索引、不修改SQL、不刷新统计信息（ANALYZE）
- 不执行任何写操作、不调用其它Skill

## 一、执行与采集

```sql
-- 估算执行计划
EXPLAIN <sql>;

-- 实际执行统计（推荐）
EXPLAIN (ANALYZE, BUFFERS) <sql>;

-- JSON格式输出（便于解析）
EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) <sql>;

-- 详细输出
EXPLAIN (ANALYZE, BUFFERS, VERBOSE) <sql>;
```

## 二、关键字段解读

| 字段 | 含义 | 优化提示 |
|------|------|---------|
| cost | 优化器成本 | 格式: 启动成本..总成本，越低越好 |
| rows | 估算行数 | 与actual rows偏差大说明统计过期 |
| width | 平均行宽(字节) | 偏大可能影响排序/哈希内存 |
| actual time | 实际耗时(ms) | 定位瓶颈算子 |
| actual rows | 实际行数 | 与估算rows偏差大→统计过期 |
| loops | 执行次数 | 嵌套循环中被驱动表可能多次 |
| Buffers: shared hit | 缓存命中 | 命中多=好，read多=需扩大缓存 |

```
访问路径性能排序（优→劣）：
Index Only Scan > Index Scan > Bitmap Index Scan + Bitmap Heap Scan > Seq Scan
```

## 三、EXPLAIN ANALYZE 输出解读

```
Nested Loop  (cost=0.43..125.50 rows=100 width=64) (actual time=0.05..1.23 rows=98 loops=1)
  ->  Index Scan using idx_user_id on users  (cost=0.43..8.45 rows=100 width=32) (actual time=0.02..0.10 rows=100 loops=1)
        Index Cond: (user_id = 100)
  ->  Index Scan using idx_order_user on orders  (cost=0.43..1.16 rows=1 width=32) (actual time=0.01..0.01 rows=1 loops=100)
        Index Cond: (user_id = users.id)
  Buffers: shared hit=203
```
- `cost=启动..总`：估算成本，用于对比不同写法。
- `actual time=启动..总`：实际耗时（毫秒），定位瓶颈算子。
- `rows=N`：估算行数；`rows=M`：实际行数。偏差大 → 统计信息过期。
- `loops=N`：操作执行次数。actual time/rows需乘以loops才是总值。
- `Buffers: shared hit/read`：缓存命中/磁盘读取，read多需扩大shared_buffers。

## 四、连接方法分析

| 连接方法 | 适用场景 | 性能特点 |
|---------|---------|---------|
| Nested Loop | 驱动表小、被驱动表有索引 | 少量数据时快，大量数据时慢 |
| Hash Join | 大表关联、无索引 | 需work_mem，等值连接最优 |
| Merge Join | 已排序数据 | 需排序，适合范围查询 |

## 五、Oracle兼容模式差异

Kingbase支持Oracle兼容模式，部分SQL的执行计划可能与Oracle不同：
- Oracle的 `/*+ INDEX(t idx) */` Hint在Kingbase中可能语法不同。
- Oracle的 `/*+ PARALLEL(t 4) */` 对应Kingbase的 `SET max_parallel_workers_per_gather = 4`。
- 分区表裁剪逻辑可能存在差异。

```sql
-- 检查兼容模式
SHOW database_mode;  -- oracle / pg

-- Oracle兼容模式下的Hint
SELECT /*+ IndexScan(t idx_name) */ * FROM t WHERE ...;
```

## 六、诊断推理链

```
EXPLAIN显示Seq Scan?
  ├─ 是 → WHERE列无索引？→ 建议建索引
  │        └─ 有索引但未用 → 隐式转换/函数/统计过期 → 改写或ANALYZE
  └─ 否 → 有 Sort? → ORDER BY不在索引中 → 考虑扩展索引
          └─ 有 Hash Join + work_mem不足? → 增大work_mem
          └─ 估算与实际偏差大？→ ANALYZE表
```

## 七、并行查询解读

```
Gather  (cost=1000.00..5000.00 rows=10000 width=64)
  Workers Planned: 4
  Workers Launched: 4
  ->  Parallel Seq Scan on big_table
        Filter: (status = 'active')
```
- `Workers Planned` vs `Workers Launched`：计划vs实际并行worker数，偏差大说明worker不足。
- Kingbase并行查询需设置 `max_parallel_workers_per_gather > 0`。

## 异常处理
- SQL语法错误返回结构化提示，不暴露底层异常栈。
- EXPLAIN ANALYZE会实际执行SQL（SELECT安全，DML需谨慎）。
- 仅解读，单次执行耗时 ≤3s，无常驻逻辑。

## 输出格式
- 输出：执行计划要点、成本/实际统计、瓶颈算子、访问路径结论、连接方法评估、并行分析、Oracle兼容差异、优化建议。
