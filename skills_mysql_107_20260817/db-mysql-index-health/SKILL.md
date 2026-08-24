---
name: "db-mysql-index-health"
description: "MySQL 索引健康体检与冗余/未使用索引清理建议技能（索引清理唯一建议 owner）。核心能力：基于 sys.schema_redundant_indexes / sys.schema_unused_indexes 与 information_schema / performance_schema 检测冗余索引（前缀重叠、可合并）、重复索引、长期未使用索引与索引使用率，评估索引健康度并产出安全清理建议（DROP INDEX 命令文本）；支持 INVISIBLE 先行观察策略以降低清理风险。适用场景：索引过多拖累写入性能、大表索引膨胀需瘦身、上线后清理废弃索引、定期索引健康巡检、定位可合并的冗余联合索引时触发。安全边界：默认仅只读分析与输出清理建议（不执行删除）；实际删除须显式授权、采用 INVISIBLE 先行观察、低峰期执行、可回滚；不删除主键/唯一约束支撑索引、不删除业务关键索引。禁用场景：不执行索引创建（归 db-mysql-index-design）、不修改表结构与数据、不刷新统计信息（归 db-mysql-stats-refresh）、不终止会话、不自动执行 DROP INDEX、不删除支撑主键/唯一约束的索引。"
version: "v1.0.0"
tags: "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL 实例地址（host:port）"
  - name: "schema_name"
    type: "string"
    required: false
    default: ""
    desc: "目标库名，缺省扫描所有业务库（排除 mysql/performance_schema/sys/information_schema）"
  - name: "cleanup_mode"
    type: "string"
    required: false
    default: "recommend"
    desc: "清理模式：recommend（仅输出清理建议）/ invisible（产出 ALTER ... INVISIBLE 观察命令）/ drop（产出 DROP INDEX 命令文本，须显式授权后人工执行）"
support_db: "mysql"
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 索引健康体检与冗余清理建议

本技能对 MySQL 索引做只读健康体检：检测冗余索引（前缀重叠、可合并）、重复索引、长期未使用索引，评估索引健康度并产出安全清理建议。默认仅分析与建议，不执行任何删除。

---

## 核心能力
- 冗余索引检测：前缀重叠（如 (a,b) 与 (a)）、可合并的联合索引
- 重复索引检测：列与顺序完全相同的多份索引
- 未使用索引检测：基于 performance_schema 索引使用统计识别零访问索引
- 索引健康度评估：索引数量/写入代价/使用率综合评分
- 安全清理建议：INVISIBLE 先行观察 → 择机 DROP，提供回滚方案

## 适用场景
- 索引过多拖累写入性能（DML 变慢、缓冲池被索引挤占）
- 大表索引膨胀需瘦身、定期索引健康巡检
- 上线后清理废弃/历史遗留索引
- 定位可合并的冗余联合索引

## 禁用场景 / 安全边界
- 不执行索引创建（归 db-mysql-index-design）、不修改表结构与数据
- 不刷新统计信息（归 db-mysql-stats-refresh）、不终止会话
- 不自动执行 DROP INDEX；实际删除须显式授权、INVISIBLE 先行、低峰期、可回滚
- 不删除支撑主键/唯一约束的索引、不删除业务关键索引
- 不调用其它 Skill、仅按需手动触发

---

## 一、冗余与重复索引检测（只读）

```sql
-- 冗余索引（前缀重叠，如 (a,b) 与 (a) 可合并）
SELECT * FROM sys.schema_redundant_indexes
WHERE table_schema NOT IN ('mysql','performance_schema','sys','information_schema');

-- 未使用索引（长期零访问，可清理候选）
SELECT * FROM sys.schema_unused_indexes
WHERE object_schema NOT IN ('mysql','performance_schema','sys','information_schema');

-- 重复索引（列与顺序完全相同）明细核对
SELECT TABLE_SCHEMA, TABLE_NAME, INDEX_NAME, GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) AS cols
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA NOT IN ('mysql','performance_schema','sys','information_schema')
GROUP BY TABLE_SCHEMA, TABLE_NAME, INDEX_NAME;
```

## 二、索引使用率与实际访问（只读）

```sql
-- 各索引读取次数（COUNT_FETCH=0 即候选清理）
SELECT OBJECT_SCHEMA, OBJECT_NAME, INDEX_NAME,
       COUNT_FETCH, COUNT_INSERT, COUNT_UPDATE, COUNT_DELETE
FROM performance_schema.table_io_waits_summary_by_index_usage
WHERE OBJECT_SCHEMA NOT IN ('mysql','performance_schema','sys','information_schema')
ORDER BY COUNT_FETCH ASC;

-- 全表索引清单与基数
SELECT TABLE_SCHEMA, TABLE_NAME, INDEX_NAME, NON_UNIQUE, SEQ_IN_INDEX, COLUMN_NAME, CARDINALITY
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA NOT IN ('mysql','performance_schema','sys','information_schema')
ORDER BY TABLE_SCHEMA, TABLE_NAME, INDEX_NAME, SEQ_IN_INDEX;
```

## 三、索引健康度评分（参考）

| 指标 | 健康 | 警告 | 风险 |
|------|------|------|------|
| 单表索引数 | ≤5 | 6-10 | >10 |
| 冗余索引对 | 0 | 1-2 | >2 |
| 零访问索引占比 | 0 | <20% | ≥20% |
| 索引大小/数据大小 | <0.5 | 0.5-1 | >1 |

> 评分仅作参考，最终清理须结合业务访问模式人工确认，避免误删高频低频错峰访问的索引。

## 四、安全清理建议（默认仅输出命令文本，不执行）

```sql
-- 步骤1：先置为 INVISIBLE 观察（零风险，优化器不再使用但索引仍在）
ALTER TABLE <schema>.<table> ALTER INDEX <redundant_idx> INVISIBLE, ALGORITHM=INPLACE, LOCK=NONE;

-- 观察窗口（如 1-2 周）无性能回归后，步骤2：正式删除
-- ALTER TABLE <schema>.<table> DROP INDEX <redundant_idx>;

-- 回滚：若 INVISIBLE 期间出现异常，立即恢复可见
-- ALTER TABLE <schema>.<table> ALTER INDEX <redundant_idx> VISIBLE;
```

### 清理前检查清单
1. 排除支撑 PRIMARY / UNIQUE 约束的索引（DROP 会破坏约束）
2. 排除近期（如 7 天内）曾有访问的索引（避免错峰低频访问误删）
3. 确认冗余判定：前缀索引 (a) 在 (a,b) 存在时方可合并删除
4. 低峰期、备份就绪、复制无大延迟

### 回滚方案
```sql
-- INVISIBLE 阶段回滚：立即可见
ALTER TABLE <schema>.<table> ALTER INDEX <idx> VISIBLE;
-- DROP 后回滚：按原定义重建（须保留原 DDL）
-- ALTER TABLE <schema>.<table> ADD INDEX <idx> (...) ALGORITHM=INPLACE, LOCK=NONE;
```

---

## 异常处理
- sys schema 未启用时提示启用 sys 视图，或回退到 information_schema.STATISTICS 比对。
- 大表 INVISIBLE/DROP 提示低峰执行，大表删除建议由在线 DDL 流程（pt-osc/gh-ost）实施。
- 仅产出建议文本，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
- 输出：冗余/重复/未使用索引清单、索引健康度评分、清理优先级排序、INVISIBLE→DROP 安全清理建议命令、回滚方案。
