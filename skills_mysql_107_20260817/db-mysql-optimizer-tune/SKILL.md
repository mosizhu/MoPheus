---
name: "db-mysql-optimizer-tune"
description: "MySQL 优化器行为调优技能（optimizer_switch 开关与 cost model 成本模型）。核心能力：解读并调优 optimizer_switch 各开关（index_condition_pushdown/MRR/batched_key_access/semijoin/materialization/derived_merge/subquery_materialization/hash_join/prefer_ordering_index 等）、查询并调优优化器成本模型（mysql.engine_cost / mysql.server_cost 的 io_block_read_cost、memory_block_read_cost、disk_temptable_*、key_compare_cost 等），结合 EXPLAIN ANALYZE 估算偏差定位优化器误判并给出开关/成本修正建议。适用场景：优化器选错索引或执行计划、范围查询未走 MRR/BKA、子查询未走 semijoin、SSD 环境下 io_block_read_cost 失真导致回表代价估算偏差、需要会话级灰度验证优化器行为时触发。安全边界：默认仅分析并输出建议 SET 命令（不执行）；实际变更优先 SESSION 级（可回滚、不影响其他连接），GLOBAL 级变更仅作建议、须人工在维护窗口显式授权执行；成本模型修改需先备份原值、低峰期执行、可回滚。禁用场景：不修改表结构与数据、不创建/删除索引（索引创建归 db-mysql-index-design）、不刷新统计信息（归 db-mysql-stats-refresh）、不终止会话、不调整非优化器类参数（如 buffer pool、连接数等归配置类技能）、不自动全局生效。"
version: "v1.0.0"
tags: "db-modify"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL 实例地址（host:port）"
  - name: "tune_target"
    type: "string"
    required: false
    default: "all"
    desc: "调优对象：optimizer_switch（优化器开关）/ cost_model（成本模型）/ all（两者都分析）"
  - name: "tune_scope"
    type: "string"
    required: false
    default: "session"
    desc: "变更作用域：session（仅当前会话，可回滚）/ global（全局建议，需评估后人工执行）"
  - name: "sql_text"
    type: "string"
    required: false
    default: ""
    desc: "可选，待诊断的 SQL，用于结合执行计划分析优化器选择偏差"
support_db: "mysql"
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 优化器调优（optimizer_switch 与 cost model）

本技能分析并调优 MySQL 优化器行为：通过 optimizer_switch 开关控制 ICP/MRR/BKA/semijoin/materialization/derived_merge/hash_join 等优化策略，并校准优化器成本模型（cost model）以修正估算偏差。默认仅分析并产出建议命令，实际变更优先会话级、可回滚。

---

## 核心能力
- 解读与调优 `optimizer_switch` 各开关对执行计划的影响
- 查询与校准优化器成本模型 `mysql.engine_cost` / `mysql.server_cost`
- 结合 `EXPLAIN ANALYZE` 估算行数/成本偏差，定位优化器误判根因
- 会话级灰度验证（SET SESSION）优化器行为，可即时回滚

## 适用场景
- 优化器选错索引或执行计划（估算偏差大）
- 范围查询未走 MRR/BKA，子查询未走 semijoin/materialization
- SSD 环境下 `io_block_read_cost` 失真导致回表代价估算偏差、优化器误判
- 临时表/排序代价估算偏高，需校准 `disk_temptable_*` 成本
- 需要会话级灰度验证某个优化器开关效果

## 禁用场景 / 安全边界
- 不修改表结构与数据、不创建/删除索引
- 不刷新统计信息（归 db-mysql-stats-refresh）
- 不终止会话、不调整非优化器类参数（buffer pool / 连接数等归配置类技能）
- 实际变更优先 SESSION 级（可回滚）；GLOBAL 级仅作建议，须人工显式授权后在维护窗口执行
- 成本模型修改需先备份原值、低峰期执行、可回滚；不调用其它 Skill、仅按需手动触发

---

## 一、optimizer_switch 开关解读与调优

```sql
-- 查看当前开关（全局与会话）
SELECT @@optimizer_switch;
SHOW VARIABLES LIKE 'optimizer_switch';

-- 会话级开启 ICP / MRR / BKA（可逆，仅影响当前连接）
SET SESSION optimizer_switch = 'index_condition_pushdown=on';
SET SESSION optimizer_switch = 'mrr=on,mrr_cost_based=off,batched_key_access=on';

-- 子查询优化相关
SET SESSION optimizer_switch = 'semijoin=on,materialization=on,subquery_materialization_cost_based=on';

-- 派生表/视图合并
SET SESSION optimizer_switch = 'derived_merge=on,merge=on';

-- MySQL 8.0.18+ Hash Join 开关
SET SESSION optimizer_switch = 'hash_join=on';

-- 排序偏好（关闭可避免优化器为消除 filesort 选错索引）
SET SESSION optimizer_switch = 'prefer_ordering_index=on';
```

### 关键开关作用与风险

| 开关 | 默认 | 作用 | 调优提示 |
|------|------|------|---------|
| index_condition_pushdown | on | 索引条件下推到引擎层过滤，减少回表 | 几乎总是开启；关闭会退化为 Using where |
| mrr / mrr_cost_based | on/on | 多范围读，随机 IO 转顺序 IO | 范围查询受益；`mrr_cost_based=off` 强制启用（BKA 需 MRR） |
| batched_key_access | off | 批量键访问，配合 MRR 提升 JOIN | 需 `mrr=on`；大表 JOIN 显著提升 |
| semijoin / materialization | on/on | 半连接与物化优化子查询 | 子查询改 JOIN 时生效；异常时可临时关闭对比 |
| derived_merge | on | 派生表合并进外层查询 | 关掉可阻止派生表物化提前，需对比执行计划 |
| hash_join | on(8.0.18+) | 大表等值 JOIN 哈希连接 | 默认开启；小表 NLJ 更优时可关 |
| prefer_ordering_index | on | 为消除 filesort 偏好用排序索引 | 误判时会选错索引，关闭后可对比 |

> 调优铁律：每次仅改动 1 个开关，用 `EXPLAIN ANALYZE` 对比前后 `actual time` 与 `query_cost`，确认收益后再保留；SESSION 级可随时 `SET SESSION optimizer_switch=DEFAULT` 回滚。

## 二、成本模型（cost model）校准

```sql
-- 查看当前成本模型
SELECT * FROM mysql.engine_cost;
SELECT * FROM mysql.server_cost;

-- 备份原值（回滚依据，必须先行）
CREATE TABLE IF NOT EXISTS mysql.engine_cost_backup LIKE mysql.engine_cost;
INSERT INTO mysql.engine_cost_backup SELECT * FROM mysql.engine_cost;

-- SSD 环境：降低随机 IO 代价，使优化器更倾向索引回表而非全表扫
UPDATE mysql.engine_cost
  SET cost_value = 0.1
  WHERE cost_name = 'io_block_read_cost'
    AND engine = 'InnoDB'
    AND device_type = 0;

-- 让优化器更倾向内存访问（相对磁盘）
UPDATE mysql.server_cost
  SET cost_value = 0.0
  WHERE cost_name = 'memory_block_read_cost';

-- 磁盘临时表代价校准（避免优化器过度回避临时表或反之）
UPDATE mysql.server_cost
  SET cost_value = 0.5
  WHERE cost_name = 'disk_temptable_create_cost';
UPDATE mysql.server_cost
  SET cost_value = 0.1
  WHERE cost_name = 'disk_temptable_row_cost';

-- 应用成本模型变更（需 FLUSH 重新加载）
FLUSH OPTIMIZER_COSTS;

-- 回滚（恢复备份）
-- TRUNCATE mysql.engine_cost; INSERT INTO mysql.engine_cost SELECT * FROM mysql.engine_cost_backup; FLUSH OPTIMIZER_COSTS;
```

### 成本模型关键项

| 表 | cost_name | 含义 | 校准提示 |
|----|-----------|------|---------|
| engine_cost | io_block_read_cost | 读一个数据页的随机 IO 代价 | SSD 可降至 0.1~0.2；默认 1.0 偏保守 |
| engine_cost | memory_block_read_cost | 读内存页代价 | 通常 0.0~0.25 |
| server_cost | disk_temptable_create_cost | 建磁盘临时表代价 | 偏高→优化器回避临时表 |
| server_cost | disk_temptable_row_cost | 磁盘临时表每行代价 | 同上，调小可允许适度临时表 |
| server_cost | key_compare_cost | 键比较代价 | 影响排序/连接代价估算 |

## 三、诊断推理链（结合 EXPLAIN ANALYZE）

```
EXPLAIN ANALYZE 显示估算 rows 与实际 rows 偏差大?
  ├─ 是 → 统计信息过期？ → 刷新统计（归 db-mysql-stats-refresh）
  │        └─ 统计正常仍偏差 → 成本模型失真 → 校准 engine_cost/server_cost
  └─ 否 → 优化器选错访问路径？
          ├─ 范围查询未走 MRR/BKA → 开启 mrr/batched_key_access
          ├─ 子查询未走 semijoin → 开启 semijoin/materialization
          ├─ 为消除 filesort 选错索引 → 评估 prefer_ordering_index=off
          └─ JOIN 算法不理想 → 评估 hash_join / STRAIGHT_JOIN（见 db-mysql-complex-query-optimize）
```

## 四、实际变更执行（modify，必须前置）

### 变更前检查清单
1. 实例状态：`SHOW STATUS LIKE 'Uptime'` → Uptime > 0
2. 备份成本模型原值（见上 §二 备份语句）；optimizer_switch 记下列表
3. 负载：低峰期（`Threads_running` 低于阈值）
4. 复制：主从无大延迟（成本模型/开关变更在主库可能影响从库回放计划）
5. 评估范围：默认 SESSION 级验证，仅在收益明确且经评审后做 GLOBAL

### 回滚方案
```sql
-- optimizer_switch 会话级即时回滚
SET SESSION optimizer_switch = DEFAULT;

-- 成本模型回滚（恢复备份）
-- TRUNCATE mysql.engine_cost; INSERT INTO mysql.engine_cost SELECT * FROM mysql.engine_cost_backup; FLUSH OPTIMIZER_COSTS;
```

### 变更后验证
```sql
EXPLAIN ANALYZE <原 SQL>;   -- 对比 actual time / query_cost 是否改善
SELECT @@optimizer_switch;  -- 确认开关生效范围（SESSION/GLOBAL）
```

---

## 异常处理
- `SET optimizer_switch` 语法错误返回结构化提示，不暴露底层异常栈。
- GLOBAL 级变更请求默认拒绝自动执行，仅产出建议命令，提示由人工在维护窗口显式授权。
- 成本模型更新后务必 `FLUSH OPTIMIZER_COSTS`，否则不生效；失败提示重试验证。
- 单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
- 输出：当前 optimizer_switch / 成本模型现状、定位的优化器误判根因、建议的开关/成本调整命令（SESSION 级可直接执行、GLOBAL 级仅建议）、回滚语句、验证方式。
