---
name: db-kingbase-sql-cursor-optimize
description: "Kingbase 游标与翻页优化建议技能。核心能力：诊断 OFFSET 深分页性能劣化，推荐 Keyset（游标/seek）分页与有序键翻页方案，解读 DECLARE CURSOR / WITH HOLD / SCROLL 的取舍。适用场景：列表深翻页慢、游标遍历大结果集、分页接口延迟随页码增大。禁用场景：仅建议，不修改 SQL 定义、不修改参数、不执行任何写操作。"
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

# Kingbase 游标与翻页优化建议

本技能诊断 OFFSET 深分页劣化，推荐 Keyset（游标/seek）分页与有序键翻页方案，解读游标（DECLARE CURSOR / WITH HOLD / SCROLL）取舍，仅建议不执行写操作。

## 核心能力
- 诊断 `OFFSET n LIMIT m` 深分页性能随偏移量线性劣化
- 推荐 Keyset 分页（WHERE key > ? ORDER BY key LIMIT m）
- 解读游标遍历：DECLARE CURSOR、WITH HOLD、SCROLL、NO SCROLL
- 给出翻页稳定性与事务边界建议
- 对比 ORDER BY 多列 + 组合索引的翻页优化

## 适用场景
- 列表/报表深翻页越来越慢（第 1000 页比第 1 页慢几十倍）
- 游标遍历大结果集的内存/锁定影响
- 分页接口延迟随页码递增
- 需要稳定游标（跨事务保持）

## 禁用场景 / 安全边界
- 仅建议，不修改 SQL 定义、不修改参数
- 不执行任何写操作、不调用其它 Skill

## 一、OFFSET 深分页问题

```sql
-- 反例：OFFSET 越大越慢，需扫描并丢弃前 N 行
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders ORDER BY id LIMIT 20 OFFSET 100000;
```
- 优化器需扫描 `OFFSET+LIMIT` 行再丢弃前 OFFSET 行，深翻页代价随页码线性增长。
- 大 OFFSET 还占用 work_mem 与排序资源。

## 二、Keyset（游标）分页方案（推荐）

```sql
-- 用上一页最后的主键作为游标，避免 OFFSET
SELECT * FROM orders
WHERE id > :last_id          -- 上一页最大 id
ORDER BY id
LIMIT 20;

-- 多列排序的游标翻页（需组合索引 (created_at, id)）
SELECT * FROM orders
WHERE (created_at, id) > (:last_created_at, :last_id)
ORDER BY created_at, id
LIMIT 20;
```
- 优势：每次只扫描 LIMIT 行，代价恒定；可利用 (排序键) 索引做 Index Scan。
- 前提：ORDER BY 列必须有唯一/稳定排序（附加主键保证确定性）。

## 三、游标（DECLARE CURSOR）取舍

```sql
-- 服务端游标，逐批 FETCH，避免一次性返回大结果
BEGIN;
DECLARE cur CURSOR FOR SELECT * FROM orders ORDER BY id;
FETCH 100 FROM cur;
-- ...
COMMIT;   -- 事务结束游标释放

-- 跨事务保持（WITH HOLD）：提交后游标仍可用，但需物化结果
DECLARE cur CURSOR WITH HOLD FOR SELECT * FROM orders ORDER BY id;

-- 双向遍历（SCROLL，开销更大）
DECLARE cur SCROLL CURSOR FOR SELECT * FROM orders ORDER BY id;
```

| 游标类型 | 特点 | 取舍 |
|---------|------|------|
| 普通 CURSOR | 绑定事务，随事务结束释放 | 轻量，但长事务持锁 |
| WITH HOLD | 跨事务保持 | 提交时物化结果，占用资源 |
| SCROLL | 可前后滚动 | 需缓存，内存开销大 |

## 四、Oracle / PostgreSQL 差异

| 维度 | Oracle | KingbaseES (PG 系) |
|------|--------|---------------------|
| 分页写法 | `WHERE ROWNUM <= 20`（12c+ 支持 OFFSET/FETCH） | `LIMIT/OFFSET` 与 `FETCH FIRST n ROWS`（兼容） |
| Keyset 分页 | 同样可用 `WHERE rowid > ...` 或键列游标 | 同左，`WHERE key > ?` 通用 |
| 游标 | 显式游标 / REF CURSOR | `DECLARE CURSOR` / 可返回游标（refcursor） |

- Kingbase 兼容 Oracle 的 `ROWNUM` 伪列（Oracle 兼容模式）；但深分页同样有性能问题，Keyset 仍是首选。
- `FETCH FIRST n ROWS ONLY` 标准语法两库通用。
- 与开源 PG 游标语法一致。

## 五、诊断推理链

```
分页慢？
  ├─ 使用 OFFSET 且页码大？ → 改为 Keyset（WHERE key>last LIMIT n）
  ├─ ORDER BY 多列？ → 建 (排序列, 主键) 组合索引支撑游标
  ├─ 排序不稳定（有重复键）？ → ORDER BY 追加主键保证确定性
  ├─ 游标遍历大结果集？
  │    └─ 长事务普通游标持锁 → 控制事务粒度
  │    └─ 需跨事务 → WITH HOLD（接受物化开销）
  │    └─ 需回滚 → SCROLL（接受缓存开销）
  └─ 统计信息过期导致计划差？ → ANALYZE（见 stats-refresh）
```

## 六、风险提示
- Keyset 分页要求排序键稳定唯一，否则可能漏/重数据；务必加主键兜底。
- WITH HOLD 游标在 COMMIT 时物化，超大结果集会占大量临时空间。
- 普通游标绑定事务，长事务会持锁并阻碍 VACUUM（见 table-maintenance）。

## 输出格式
- 输出：分页/游标问题定位、Keyset 改写方案、所需索引建议、游标类型取舍、Oracle/PG 差异。
