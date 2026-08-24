---
name: db-kingbase-sql-aggregation-optimize
description: "Kingbase 分组聚合优化建议技能。核心能力：针对 GROUP BY / 聚合函数 / DISTINCT / 窗口函数 的执行计划（HashAggregate / GroupAggregate / MixedAggregate），结合覆盖索引、work_mem、并行聚合给出优化方案。适用场景：大表分组统计慢、HashAggregate 内存溢出、DISTINCT 去重慢、窗口函数重复计算。禁用场景：仅建议，不创建索引、不修改参数、不执行任何写操作。"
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

# Kingbase 分组聚合优化建议

本技能针对 GROUP BY / 聚合函数 / DISTINCT / 窗口函数 的执行计划，结合覆盖索引、work_mem 与并行聚合给出优化方案，仅建议不执行写操作。

## 核心能力
- 解读聚合算子：HashAggregate / GroupAggregate / MixedAggregate / 并行 Partial-Finalize Aggregate
- 识别聚合内存溢出（work_mem 不足 → 落盘）
- 给出覆盖索引（INCLUDE）、部分索引（WHERE）、排序索引避免 GroupAggregate 额外 Sort
- DISTINCT 去重优化、窗口函数替代自连接
- 并行聚合评估

## 适用场景
- 大表 GROUP BY 统计慢
- HashAggregate 出现外排（Batch / 磁盘）
- DISTINCT 大结果集去重慢
- 多窗口函数重复扫描同一表

## 禁用场景 / 安全边界
- 仅建议，不创建索引、不修改参数
- 不执行任何写操作、不调用其它 Skill

## 一、聚合算子识别

```sql
EXPLAIN (ANALYZE, BUFFERS) <agg_sql>;
```

```
HashAggregate  (cost=... rows=...) (actual time=... rows=...)
  Group Key: dept_id
  Batches: 3  Memory Usage: 4096kB   -- Batches>1 表示哈希表溢出到磁盘
  ->  Seq Scan on emp
```
- `HashAggregate`：基于哈希，需 work_mem；分组基数大时易溢出 → 增大 work_mem 或加索引让优化器选 GroupAggregate。
- `GroupAggregate`：要求输入已按 GROUP BY 排序；若有索引保证有序可省 Sort，否则先 Sort 再聚合。
- `MixedAggregate`：混合策略（部分分组用哈希、部分用排序）。
- 并行：`Partial Aggregate` + `Finalize Aggregate`。

## 二、关键参数

```sql
SHOW work_mem;                       -- 聚合/排序内存上限
-- 覆盖索引避免回表（仅建议，不执行）
-- CREATE INDEX idx_emp_dept_include ON emp (dept_id) INCLUDE (salary);
```

## 三、优化手段

```
聚合慢？
  ├─ HashAggregate Batches>1（溢出）？
  │    └─ 会话级增大 work_mem
  │    └─ 或建 (group_key) INCLUDE(聚合列) 覆盖索引 → 走 GroupAggregate 免哈希
  ├─ GroupAggregate 前有 Sort？
  │    └─ 建 (group_key) 索引（或含 ORDER BY 列）避免排序
  ├─ DISTINCT 大结果集慢？
  │    └─ 同 HashAggregate 溢出思路；或改写 EXISTS/NOT EXISTS 替代
  ├─ 多个窗口函数重复扫描？
  │    └─ 合并为单个 SELECT 中多个窗口，或用物化 CTE 一次扫描
  └─ 大表聚合可并行？ → 见 sql-parallel-advisor
```

## 四、覆盖索引与部分索引（建议语法）

```sql
-- 覆盖索引：聚合列放入 INCLUDE，避免回表
-- CREATE INDEX idx_emp_dept_cover ON emp (dept_id) INCLUDE (salary, commission);

-- 部分索引：只索引常用过滤条件，缩小聚合扫描范围
-- CREATE INDEX idx_emp_active ON emp (dept_id) WHERE status = 'ACTIVE';
```
> 以上为建议，本技能不实际执行 CREATE INDEX（见 index-design / index-optimization）。

## 五、Oracle / PostgreSQL 差异

| 维度 | Oracle | KingbaseES (PG 系) |
|------|--------|---------------------|
| 聚合策略 | HASH GROUP BY / SORT GROUP BY | HashAggregate / GroupAggregate / MixedAggregate |
| 高级分组 | ROLLUP / CUBE / GROUPING SETS | 同样支持 ROLLUP / CUBE / GROUPING SETS |
| 覆盖索引 | 通过 Index-Organized / 函数索引 | INCLUDE 覆盖列（PG 11+ 特性，Kingbase 支持） |
| 并行聚合 | 自动并行 + Hint | 优化器自动 Partial/Finalize，GUC 控制并行度 |

- Kingbase 与开源 PG 聚合机制一致。
- 覆盖索引 INCLUDE 语法与 Oracle 的"仅索引扫描"目标一致，但实现不同。
- 高级分组（ROLLUP/CUBE）两库均支持，写法兼容。

## 六、风险提示
- work_mem 增大仅会话级安全；实例级过大在并发高时 OOM。
- 覆盖索引增加写放大，仅在聚合为热点时建。
- EXPLAIN ANALYZE 会真实执行 SELECT（聚合可能耗时）。

## 输出格式
- 输出：聚合算子解读、溢出/排序瓶颈、覆盖/部分索引建议、work_mem 建议、窗口函数改写、Oracle/PG 差异。
