---
name: db-kingbase-sql-parallel-advisor
description: "Kingbase 并行查询适用性评估技能。核心能力：评估单条 SQL 是否适合并行执行，解读执行计划中的并行算子（Gather / Parallel Seq Scan / Parallel Index Scan / Partial-Finalize Aggregate），检查并行参数（max_parallel_workers_per_gather 等）与并行安全性。适用场景：分析大表全表扫描/聚合是否可并行加速、定位并行未生效原因、评估并行度配置。禁用场景：仅评估与建议，不修改参数、不创建索引、不执行任何写操作。"
version: v1.0.0
tags:
  - "db-query"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
support_db: kingbase
safe_level: query
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 并行查询适用性评估

本技能评估单条 SQL 是否适合并行执行，识别执行计划中的并行算子，检查并行相关参数与并行安全性，仅评估并产出优化建议，不执行任何写操作。

## 核心能力
- 评估 SQL 是否适合并行（大表扫描、大批量聚合、无频繁函数副作用）
- 解读执行计划并行算子：Gather / Gather Merge / Parallel Seq Scan / Parallel Index Scan / Parallel Bitmap Heap Scan / Partial Aggregate / Finalize Aggregate
- 检查并行参数：max_parallel_workers_per_gather、max_parallel_workers、max_worker_processes、min_parallel_table_scan_size、min_parallel_index_scan_size、parallel_setup_cost、parallel_tuple_cost
- 检查并行安全性：函数/算子的 parallel_safe 属性
- 给出并行度（worker 数量）建议

## 适用场景
- 大表全表扫描/大批量聚合希望并行加速
- EXPLAIN 计划里出现 Seq Scan 但无 Gather（并行未生效）
- 并行执行但实际仅启动少量 worker（Workers Launched < Workers Planned）
- 评估 max_parallel_workers_per_gather 等参数合理性

## 禁用场景 / 安全边界
- 仅评估与建议，不修改任何 GUC 参数、不创建索引
- 不执行任何写操作、不调用其它 Skill
- 不强制在 OLTP 小查询开启并行（会增加开销）

## 一、并行查询关键参数

```sql
SHOW max_parallel_workers_per_gather;  -- 每个 Gather 节点的并行 worker 数，默认 2
SHOW max_parallel_workers;             -- 实例级最大并行 worker 总数，默认 8
SHOW max_worker_processes;             -- 后台进程上限，需 >= max_parallel_workers
SHOW min_parallel_table_scan_size;     -- 触发并行顺序扫描的最小表尺寸，默认 8MB
SHOW min_parallel_index_scan_size;     -- 触发并行索引扫描的最小索引尺寸，默认 512kB
SHOW parallel_setup_cost;              -- 启动并行的固定代价，默认 1000
SHOW parallel_tuple_cost;              -- 每个 tuple 的并行传输代价，默认 0.1
SHOW force_parallel_mode;              -- 调试用，默认 off
```

## 二、适用性评估方法

```
评估 SQL 是否适合并行：
├─ 扫描行数大（表尺寸 > min_parallel_table_scan_size）？ → 可能并行顺序扫描
├─ 存在大批量聚合（COUNT/SUM/GROUP BY）？ → 可能 Partial/Finalize 并行聚合
├─ 是否存在并行不安全因素？
│    ├─ 含 volatile 函数（random()/timeofday()/序列 nextval）？ → parallel_unsafe，无法并行
│    ├─ 含 CTE 被多次引用且未物化？ → 可能影响
│    └─ 含写操作/触发器？ → 不会并行
└─ 并行代价是否被高估？
     ├─ parallel_setup_cost/parallel_tuple_cost 过大？ → 优化器倾向不用并行
     └─ max_parallel_workers_per_gather = 0？ → 完全禁用并行
```

## 三、执行计划识别并行

```sql
EXPLAIN (ANALYZE, BUFFERS) <sql>;
```

```
Gather  (cost=1000.00..5234.56 rows=120000 width=48) (actual time=0.42..312.5 rows=120000 loops=1)
  Workers Planned: 4
  Workers Launched: 4
  ->  Parallel Seq Scan on orders  (actual time=0.03..120.4 rows=30000 loops=4)
        Filter: (status = 'ACTIVE')
        Rows Removed by Filter: 5000
```
- `Workers Planned` vs `Workers Launched`：计划 vs 实际 worker 数。偏差大说明 worker 资源不足（max_parallel_workers 已用尽）。
- `Parallel Seq Scan` / `Parallel Index Scan`：并行扫描算子。
- 并行聚合标志位：`Partial Aggregate` → 各 worker 局部聚合，`Finalize Aggregate` → 汇总。
- `Gather Merge`：并行子节点已按 ORDER BY 排序，合并时保序。
- 注意：cost 起点为 1000 表示已考虑并行启动代价。

## 四、Oracle / PostgreSQL 差异

| 维度 | Oracle | KingbaseES (PG 系) |
|------|--------|---------------------|
| 开启并行方式 | Hint `/*+ PARALLEL(t 8) */` 或 `ALTER TABLE ... PARALLEL 8` | 会话级 GUC `SET max_parallel_workers_per_gather=8`（无表级并行 DDL，靠优化器自动决策） |
| 并行粒度 | 表/索引级声明并行度 | 由表尺寸 + 代价模型动态决定 worker 数 |
| 诊断视图 | `V$PQ_*` | 执行计划 Gather 节点 + `EXPLAIN ANALYZE` |

- 与 Oracle 不同，Kingbase 没有 `ALTER TABLE ... PARALLEL n` 这种表级并行声明；并行是优化器基于参数与代价自动选择的。
- 与开源 PG 基本一致（Kingbase 基于 PG 内核）；Oracle 兼容模式下不可直接用 `/*+ PARALLEL */` 控制 Kingbase 并行度，应改用 GUC。
- Kingbase 提供了部分 Oracle 兼容的并行语法，但生产上仍以 `max_parallel_workers_per_gather` 等 GUC 控制为准。

## 五、诊断推理链

```
EXPLAIN 无 Gather 节点？
  ├─ 表尺寸 < min_parallel_table_scan_size → 调小阈值或仅大表有效
  ├─ max_parallel_workers_per_gather = 0 → 设为 2~8
  ├─ parallel_setup_cost 过高 → 适当调小（如 100~1000）
  ├─ SQL 含 volatile 函数 → 无法并行，需改写
  └─ 子查询/CTE 限制 → 检查 plan 结构
Workers Launched < Workers Planned？
  └─ max_parallel_workers / max_worker_processes 不足 → 调大并确认实例资源
并行仍慢？
  └─ 数据倾斜 / 单 worker 瓶颈 → 检查并行键分布
```

## 六、风险提示
- 并行会增加 CPU/内存/连接开销，OLTP 小查询勿盲目开启。
- `parallel_setup_cost` 过低可能导致优化器过度并行化小查询。
- EXPLAIN ANALYZE 会真实执行 SELECT，注意只读场景使用。

## 输出格式
- 输出：并行适用性结论、执行计划并行算子解读、并行参数现状、未并行根因、并行度建议、Oracle/PG 差异说明。
