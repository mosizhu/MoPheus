---
name: "db-mysql-explain-analyze"
description: "MySQL 执行计划深度解读技能。核心能力：对 SQL 执行 EXPLAIN / EXPLAIN ANALYZE 并解读，覆盖 FORMAT=JSON 成本模型（cost_info）、MySQL 8.0+ 实际执行耗时（actual time）、访问类型、索引选择、Using filesort/temporary 等。适用场景：定位全表扫描/索引失效、解读 EXPLAIN ANALYZE 实际耗时与估算偏差、优化器选错索引诊断。禁用场景：本技能仅解读执行计划并产出优化建议，不创建索引、不修改 SQL、不刷新统计信息、不执行任何写操作。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL 实例地址（host:port）"
  - name: "sql_text"
    type: "string"
    required: true
    default: ""
    desc: "待解读执行计划的 SQL 语句"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 执行计划深度解读

本技能执行 EXPLAIN / EXPLAIN ANALYZE 并深度解读执行计划，定位性能瓶颈并产出优化建议，仅解读、不执行任何写操作。

---

## 核心能力
- `EXPLAIN` / `EXPLAIN FORMAT=JSON` 成本模型（cost_info）解读
- `EXPLAIN ANALYZE`（MySQL 8.0+）实际执行耗时（actual time）与估算偏差分析
- 访问类型（type）、索引选择（key/possible_keys）、Extra 信息解读
- 识别全表扫描、索引失效、filesort、临时表

## 适用场景
- 定位全表扫描 / 索引失效
- 解读 EXPLAIN ANALYZE 实际耗时与估算行数偏差
- 优化器选错索引（估算偏差大）诊断
- 对比不同写法的执行计划差异

## 禁用场景 / 安全边界
- 仅解读执行计划并产出优化建议
- 不创建索引、不修改 SQL、不刷新统计信息
- 不执行任何写操作、不调用其它 Skill、仅按需手动触发

---

## 一、执行与采集

```sql
-- 基础执行计划
EXPLAIN <sql>;

-- JSON 成本模型（含 cost_info、used_index、attached_condition）
EXPLAIN FORMAT=JSON <sql>\G

-- 实际执行耗时（MySQL 8.0+，含 actual time / rows 实际值）
EXPLAIN ANALYZE <sql>;
```

## 二、关键字段解读

| 字段 | 含义 | 优化提示 |
|------|------|---------|
| select_type | 查询类型 | DEPENDENT SUBQUERY 等需关注 |
| type | 访问类型 | ALL=全表扫描（最差）；目标 ref/range/const |
| key | 实际使用索引 | NULL=未用索引 |
| rows | 估算扫描行数 | 与 EXPLAIN ANALYZE 实际行数偏差大说明统计过期 |
| filtered | 过滤比例 | 偏低说明回表后过滤多 |
| Extra | 额外信息 | Using filesort / Using temporary 需优化；Using index=覆盖索引（好） |

```
访问类型性能排序（优→劣）：
system > const > eq_ref > ref > range > index > ALL
```

## 三、FORMAT=JSON 重点

```json
{
  "query_block": {
    "cost_info": { "query_cost": "123.45" },
    "table": {
      "access_type": "ref",
      "key": "idx_user",
      "used_columns": ["id","user_id","amount"],
      "attached_condition": "(`db`.`t`.`status` = 1)",
      "rows_examined_per_scan": 100
    }
  }
}
```
- `query_cost`：整体成本，越低越好，用于对比不同写法。
- `attached_condition`：引擎层未能用索引过滤、回表后过滤的条件。
- `used_columns`：是否覆盖查询列（覆盖索引标志）。

## 四、EXPLAIN ANALYZE 实际耗时（8.0+）

```
-> Nested loop inner join  (cost=123 rows=100) (actual time=0.5..2.3 rows=98)
   -> Index lookup on t using idx_user (user_id=100)  (actual time=0.1..0.2 rows=100)
   -> Filter: (t.status=1)  (actual time=0.02..0.02 rows=0.98)
```
- `actual time=开始..结束`：各算子真实耗时（毫秒）。
- `rows=N`：估算行数；`rows=M`：实际行数。偏差大 → 统计信息过期（统计信息刷新由专项技能负责）。
- 某算子 `actual time` 占比高 → 瓶颈所在。

## 五、诊断推理链

```
EXPLAIN 显示 type=ALL?
  ├─ 是 → WHERE/ JOIN 列无索引？→ 建议建索引（由索引设计专项技能负责）
  │        └─ 有索引但未用 → 隐式转换/列上函数/统计过期 → 改写或刷新统计
  └─ 否 → Extra 有 Using filesort? → ORDER BY 不在索引中 → 扩展索引
          └─ Extra 有 Using temporary? → GROUP BY/DISTINCT 无索引 → 优化或加复合索引
```

---

## 异常处理
- SQL 语法错误返回结构化提示，不暴露底层异常栈。
- EXPLAIN ANALYZE 在 <8.0 不支持时回退到 EXPLAIN FORMAT=JSON 并提示版本限制。
- 仅解读，单次执行耗时 ≤3s（ANALYZE 实际执行随数据量，但仅按需触发），无常驻逻辑。

## 输出格式
- 输出：执行计划要点、成本/实际耗时、瓶颈算子、索引选择结论、优化建议（含索引设计、统计信息刷新、SQL 改写等方向）。
