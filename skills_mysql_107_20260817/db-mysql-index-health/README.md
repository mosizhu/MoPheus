# MySQL 索引健康体检与冗余清理建议 说明文档

## 能力简介
对 MySQL 索引做只读健康体检：基于 sys.schema_redundant_indexes / sys.schema_unused_indexes 与 information_schema / performance_schema，检测冗余索引（前缀重叠、可合并）、重复索引、长期未使用索引，评估索引健康度并产出安全清理建议（DROP INDEX 命令文本）。采用 INVISIBLE 先行观察策略降低清理风险，是索引清理建议的唯一 owner（索引创建归 db-mysql-index-design）。

## 适用场景
- 索引过多拖累写入性能（DML 变慢、缓冲池被索引挤占）
- 大表索引膨胀需瘦身、定期索引健康巡检
- 上线后清理废弃/历史遗留索引
- 定位可合并的冗余联合索引

## 触发话术
- "这个表索引太多了，帮我做个索引健康体检"
- "有哪些冗余索引可以清理，给我建议"
- "哪些索引长期没被使用，可以删掉"
- "帮我校验下这些索引有没有重复或前缀重叠的"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| schema_name | string | 否 | | 目标库名，缺省扫描所有业务库（排除系统库） |
| cleanup_mode | string | 否 | recommend | 清理模式：recommend（仅输出清理建议）/ invisible（产出 INVISIBLE 观察命令）/ drop（产出 DROP INDEX 命令文本，须显式授权后人工执行） |

## 输出示例
```
=== 索引健康度评分 ===
单表索引数: 12 (风险)
冗余索引对: 3 (风险)
零访问索引占比: 25% (风险)
索引/数据大小比: 1.3 (风险)
结论: 索引膨胀，建议瘦身

=== 冗余/未使用索引清单 ===
1.冗余: orders.idx_user (user_id) 可被 orders.idx_user_status (user_id,status) 合并
2.未使用: orders.idx_old_channel (channel) COUNT_FETCH=0 持续 30 天
3.重复: orders.idx_a 与 orders.idx_a_dup 列序完全相同

=== 安全清理建议（INVISIBLE → DROP）===
ALTER TABLE orders ALTER INDEX idx_old_channel INVISIBLE, ALGORITHM=INPLACE, LOCK=NONE;
-- 观察 1-2 周无回归后：ALTER TABLE orders DROP INDEX idx_old_channel;
-- 回滚：ALTER TABLE orders ALTER INDEX idx_old_channel VISIBLE;
```

## 安全边界
- 本技能安全等级为 query，仅做只读分析与输出清理建议，不执行任何删除
- 实际删除（DROP INDEX）须显式授权，且采用 INVISIBLE 先行观察、低峰期、可回滚
- 不删除支撑主键/唯一约束的索引、不删除业务关键索引
- 清理判定结合业务访问模式人工确认，避免误删错峰低频访问索引
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不执行索引创建（归 db-mysql-index-design）
- 不修改表结构与数据、不执行数据销毁
- 不刷新统计信息（归 db-mysql-stats-refresh）
- 不终止会话、不自动执行 DROP INDEX
- 不删除支撑主键/唯一约束的索引、不删除业务关键索引
- 不调用其它 Skill、仅按需手动触发

## 版本记录
- 2026-08-17 初版：补齐索引域缺失的"冗余/未使用索引清理建议"owner（索引创建已有 db-mysql-index-design，未使用索引检测散落于 db-mysql-slow-query-find 但无专门清理建议 owner）；遵循标准化 9 字段带引号 YAML 与 README 8 模块。
