---
name: db-kingbase-sql-hint-advisor
description: "Kingbase 优化器提示（Hint）使用建议技能。核心能力：针对执行计划选错的 SQL，给出 Kingbase 原生 Hint 语法（IndexScan/SeqScan/HashJoin/Leading 等）或 enable_* GUC 改写建议，解读 Hint 是否生效。适用场景：统计信息临时不可用导致的计划抖动、急需稳定执行计划、对比不同连接方式优劣。禁用场景：仅产出 Hint/参数建议，不修改 SQL 定义、不修改参数、不执行任何写操作。"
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

# Kingbase 优化器提示（Hint）使用建议

本技能针对执行计划选错的 SQL，给出 Kingbase 原生 Hint 或 enable_* GUC 改写建议，解读 Hint 是否生效，仅建议不执行写操作。

## 核心能力
- 给出 Kingbase 原生 Hint 语法：扫描类（IndexScan/SeqScan/IndexOnlyScan）、连接类（NestLoop/HashJoin/MergeJoin/Leading）、行数类（Rows）、并行类（Parallel）
- 给出 enable_* GUC 临时干预方案（enable_seqscan/enable_indexscan/enable_nestloop/enable_hashjoin/enable_mergejoin/enable_material）
- 验证 Hint 是否生效（通过 EXPLAIN 对比）
- 提示 Hint 与 Oracle/PG 的差异与陷阱

## 适用场景
- 统计信息过期/缺失导致计划临时抖动，急需稳定计划
- 优化器在等价计划间选错（如该走索引却走全表）
- 排查不同连接顺序/连接方式对性能的影响
- 作为 ANALYZE / 建索引前的临时止血手段

## 禁用场景 / 安全边界
- 仅产出 Hint/参数建议，不修改 SQL 定义、不修改实例参数
- 不执行任何写操作、不调用其它 Skill
- Hint 仅作临时/诊断手段，根治仍需 ANALYZE 或建索引

## 一、Kingbase 原生 Hint 语法（Oracle 兼容模式）

Hint 写在 `/*+ ... */` 注释中，位于 SELECT 之后：

```sql
-- 强制索引扫描
SELECT /*+ IndexScan(orders idx_orders_user) */ * FROM orders WHERE user_id = 100;

-- 强制顺序扫描
SELECT /*+ SeqScan(orders) */ * FROM orders;

-- 强制覆盖索引扫描
SELECT /*+ IndexOnlyScan(orders idx_orders_cover) */ user_id FROM orders;

-- 指定连接方式
SELECT /*+ HashJoin(a b) */ * FROM a JOIN b ON a.id = b.aid;
SELECT /*+ NestLoop(a b) */ * FROM a JOIN b ON a.id = b.aid;
SELECT /*+ MergeJoin(a b) */ * FROM a JOIN b ON a.id = b.aid;

-- 指定连接顺序（驱动表在前）
SELECT /*+ Leading(a b) */ * FROM a JOIN b ON a.id = b.aid;

-- 修正估算行数（调试用）
SELECT /*+ Rows(a b #1000) */ * FROM a JOIN b ON a.id = b.aid;

-- 阻止某种扫描
SELECT /*+ NoIndexScan(orders) */ * FROM orders;
```

> 说明：Kingbase 的 Hint 为内置能力（部分版本需在 Oracle 兼容模式下生效，或会话启用 hint 插件）。语法关键字为 `IndexScan/SeqScan/HashJoin/...`，与 Oracle 的 `INDEX/FULL/USE_HASH` 不同（见第四节）。对象名使用表名或别名，必须与 SQL 中一致。

## 二、enable_* GUC 临时干预（通用、无需 Hint 插件）

当不便改动 SQL 文本时，可在会话级通过参数强制/禁止某种计划：

```sql
SET enable_seqscan = off;     -- 禁止顺序扫描（迫使优化器优先索引）
SET enable_indexscan = on;    -- 允许索引扫描
SET enable_bitmapscan = on;
SET enable_nestloop = off;    -- 禁止嵌套循环
SET enable_hashjoin = on;     -- 允许哈希连接
SET enable_mergejoin = on;
SET enable_material = off;    -- 禁止物化
-- 验证
EXPLAIN <sql>;
RESET enable_seqscan;         -- 用后务必恢复，避免影响其它查询
```

> 注意：`SET enable_* = off` 是"尽量不用"而非"绝对禁止"；若别无可选计划，优化器仍可能退回到该路径。

## 三、Hint 生效验证

```sql
-- 对比加 Hint 前后
EXPLAIN (ANALYZE, BUFFERS) <原始sql>;
EXPLAIN (ANALYZE, BUFFERS) <带hint的sql>;
-- 看执行路径（Seq Scan → Index Scan）与 cost/actual time 是否变化
```

## 四、Oracle / PostgreSQL 差异

| 目的 | Oracle Hint | Kingbase Hint | 开源 PG |
|------|-------------|---------------|---------|
| 强制索引 | `/*+ INDEX(t idx) */` | `/*+ IndexScan(t idx) */` | 需 pg_hint_plan 扩展 |
| 全表扫描 | `/*+ FULL(t) */` | `/*+ SeqScan(t) */` | 需 pg_hint_plan 扩展 |
| 哈希连接 | `/*+ USE_HASH(a b) */` | `/*+ HashJoin(a b) */` | 需 pg_hint_plan 扩展 |
| 连接顺序 | `/*+ LEADING(a b) */` | `/*+ Leading(a b) */` | 需 pg_hint_plan 扩展 |
| 并行 | `/*+ PARALLEL(t 8) */` | 改用 GUC（无表级并行） | 需 pg_hint_plan 扩展 |

- Kingbase 原生支持 Hint（内置），而开源 PG 必须安装 `pg_hint_plan` 扩展才有注释 Hint。
- Kingbase Oracle 兼容模式下 Hint 关键字风格与 Oracle 类似但不完全一致（IndexScan vs INDEX）。
- Kingbase 没有 Oracle 那种表级/会话级 `PARALLEL` Hint 精确控制并行度，并行度通过 `max_parallel_workers_per_gather` GUC 控制。

## 五、诊断推理链

```
计划选错？
  ├─ 该走索引却 Seq Scan？
  │    └─ 先用 /*+ IndexScan */ 验证索引本身可用
  │    └─ 根因多为统计过期 → 建议 ANALYZE（见 stats-refresh）
  ├─ 连接方法错？ → /*+ HashJoin/NestLoop/MergeJoin */ + Leading
  ├─ 估算行数偏差大？ → /*+ Rows */ 仅调试，根因仍是 ANALYZE
  └─ Hint 不生效？
       ├─ 语法/对象名不匹配（注意别名） → 修正
       ├─ 兼容模式未开启 → 切 Oracle 模式或改用 GUC
       └─ 别无可选计划 → off 类 GUC 被忽略
```

## 六、风险提示
- Hint 会使计划"钉死"，统计信息更新后可能反而更差；优先根治（ANALYZE/建索引）。
- `enable_* = off` 仅在会话级临时使用，务必 RESET。
- Hint 不修改数据，但 EXPLAIN ANALYZE 会真实执行 SELECT。

## 输出格式
- 输出：问题定位、推荐 Hint 或 GUC、验证方法（EXPLAIN 对比）、Oracle/PG 差异、根治建议。
