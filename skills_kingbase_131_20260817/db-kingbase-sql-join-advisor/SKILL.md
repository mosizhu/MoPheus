---
name: db-kingbase-sql-join-advisor
description: "Kingbase 连接方式选择建议技能。核心能力：基于 EXPLAIN 解读 Nested Loop / Hash Join / Merge Join 三类连接方法的适用条件，结合数据量、连接键索引、work_mem 给出连接方式优化与改写建议。适用场景：大表关联慢、连接方法选错、Hash Join 内存不足倾斜、Merge Join 额外排序开销。禁用场景：仅分析与建议，不修改参数、不创建索引、不执行任何写操作。"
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

# Kingbase 连接方式选择建议

本技能基于执行计划解读三类连接方法（Nested Loop / Hash Join / Merge Join），结合数据量、连接键索引与 work_mem 给出连接方式优化与改写建议，仅分析不执行写操作。

## 核心能力
- 解读 EXPLAIN 中的连接算子与代价
- 给出三类连接的适用条件决策树
- 结合连接键索引、数据有序性、work_mem 评估最优连接
- 给出连接方式改写（Hint/GUC）与索引/排序建议
- 识别 Hash Join 内存不足（Batch/倾斜）与 Merge Join 额外排序

## 适用场景
- 大表 JOIN 慢、连接方法选错
- Hash Join 出现多 Batch（work_mem 不足）
- Merge Join 因无序数据产生额外 Sort 开销
- 小表驱动大表但走了 Hash Join

## 禁用场景 / 安全边界
- 仅分析与建议，不修改参数、不创建索引
- 不执行任何写操作、不调用其它 Skill

## 一、三类连接方法对比

| 连接方法 | 驱动侧 | 适用条件 | 关键代价 | 劣势 |
|---------|--------|---------|---------|------|
| Nested Loop | 外表小、内表有索引 | 结果集小、被驱动表连接键有索引 | 低（走索引） | 大表放大 loops，极慢 |
| Hash Join | 内表可装入 work_mem | 大表等值连接、无索引 | 建哈希表 + 探测 | work_mem 不足 → 多 Batch 落盘 |
| Merge Join | 两表已按连接键排序 | 大表范围/等值连接、已排序 | 一次归并 | 无序则需额外 Sort |

## 二、关键参数与视图

```sql
SHOW work_mem;                       -- 每个算子可用内存，默认 4MB；Hash/Merge/Sort 受此限制
EXPLAIN (ANALYZE, BUFFERS) <join_sql>;
-- 查看内表连接键是否有索引
\d <inner_table>;
SELECT indexname, indexdef FROM sys_indexes WHERE tablename='<inner_table>';
```

## 三、执行计划识别

```
Hash Join  (cost=... rows=...)
  Hash Cond: (a.id = b.aid)
  ->  Seq Scan on a
  ->  Hash
        ->  Seq Scan on b
```
- 出现 `Batches: 2` 或 `Memory Usage` 接近 work_mem → Hash 表溢出到磁盘，需增大 work_mem 或缩减内表。

```
Merge Join
  Merge Cond: (a.id = b.aid)
  ->  Sort / Index Scan using idx on a   -- 若 Sort 说明原本无序
  ->  Sort / Index Scan using idx on b
```
- 两子节点出现 `Sort` 说明需要额外排序；若连接键已有索引（Index Scan 已有序）则可省去 Sort。

```
Nested Loop
  ->  Index Scan using idx_b on b  (loops=N)
```
- loops 很大且每次返回多行 → 嵌套循环代价高，应改为 Hash/Merge。

## 四、Oracle / PostgreSQL 差异

| 维度 | Oracle | KingbaseES (PG 系) |
|------|--------|---------------------|
| 连接类型 | Nested Loops / Hash Join / Sort Merge / Cartesian | 同左三类（无 Cartesian 自动，除非无连接条件） |
| 控制方式 | Hint `USE_HASH/USE_NL/USE_MERGE` | Hint `HashJoin/NestLoop/MergeJoin/Leading` 或 enable_* GUC |
| 内存参数 | PGA_AGGREGATE_TARGET | work_mem（每算子） |

- Kingbase 与开源 PG 的连接算法一致（基于 PG 内核）。
- 与 Oracle 差异主要在 Hint 关键字与内存管理机制（PGA vs work_mem）。

## 五、诊断推理链

```
JOIN 慢？
  ├─ Nested Loop + 大 loops？
  │    └─ 内表连接键无索引 → 建索引（见 index-design）
  │    └─ 结果集大 → 改用 Hash/Merge（enable_nestloop=off 验证）
  ├─ Hash Join + Batches>1 / Memory 溢出？
  │    └─ 增大 work_mem（会话级）或缩减内表
  │    └─ 内表远大于外表 → 调整 Leading（小表做内表建哈希）
  ├─ Merge Join + 子节点有 Sort？
  │    └─ 连接键建索引避免排序，或数据本身有序则无需
  └─ 连接顺序差？ → /*+ Leading(小表 大表) */ 调整驱动顺序
```

## 六、风险提示
- 盲目增大 work_mem 会在并发大时耗尽内存；建议会话级临时调整。
- Hint 仅临时手段，根治靠索引/统计信息/表结构。
- EXPLAIN ANALYZE 会真实执行 SELECT。

## 输出格式
- 输出：连接方法解读、代价与瓶颈、最优连接建议、索引/排序/work_mem 建议、Oracle/PG 差异。
