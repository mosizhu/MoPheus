# MySQL 优化器调优（optimizer_switch 与 cost model） 说明文档

## 能力简介
分析并调优 MySQL 优化器行为：通过 optimizer_switch 开关控制索引条件下推（ICP）、多范围读（MRR）、批量键访问（BKA）、半连接（semijoin）、物化（materialization）、派生表合并（derived_merge）、哈希连接（hash_join）等优化策略；并查询与校准优化器成本模型（mysql.engine_cost / mysql.server_cost 的 io_block_read_cost、memory_block_read_cost、disk_temptable_*、key_compare_cost 等）。结合 EXPLAIN ANALYZE 的估算偏差定位优化器误判根因，给出可回滚的开关/成本修正方案。默认仅分析并输出建议命令，实际变更优先会话级。

## 适用场景
- 优化器选错索引或执行计划、估算行数/成本偏差大
- 范围查询未走 MRR/BKA，子查询未走 semijoin/materialization
- SSD 环境下 io_block_read_cost 失真，导致回表代价估算偏差、优化器误判
- 临时表/排序代价估算偏高，需校准 disk_temptable_* 成本
- 需要会话级灰度验证某个优化器开关效果

## 触发话术
- "这个查询优化器选错了索引，帮我看看是不是优化器开关的问题"
- "范围查询为什么没走 MRR/BKA，能不能调优化器"
- "SSD 上回表代价估算偏高，帮我校准一下成本模型"
- "帮我分析下 optimizer_switch 该怎么调优"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| tune_target | string | 否 | all | 调优对象：optimizer_switch（优化器开关）/ cost_model（成本模型）/ all |
| tune_scope | string | 否 | session | 变更作用域：session（仅当前会话，可回滚）/ global（全局建议，需评估后人工执行） |
| sql_text | string | 否 | | 可选，待诊断的 SQL，用于结合执行计划分析优化器选择偏差 |

## 输出示例
```
=== 优化器现状 ===
optimizer_switch: index_condition_pushdown=on, mrr=on, mrr_cost_based=on, batched_key_access=off, semijoin=on, ...
engine_cost.io_block_read_cost: 1.0 (默认, 机械盘假设)

=== 根因定位 ===
SQL 为范围查询 + JOIN，EXPLAIN ANALYZE 显示未走 BKA，actual time 偏高；
mrr_cost_based=on 导致优化器基于成本放弃 MRR。SSD 环境 io_block_read_cost=1.0 偏保守。

=== 建议变更（SESSION 级，可回滚）===
SET SESSION optimizer_switch = 'mrr=on,mrr_cost_based=off,batched_key_access=on';
UPDATE mysql.engine_cost SET cost_value=0.1 WHERE cost_name='io_block_read_cost' AND engine='InnoDB' AND device_type=0;
FLUSH OPTIMIZER_COSTS;

=== 回滚 ===
SET SESSION optimizer_switch = DEFAULT;
TRUNCATE mysql.engine_cost; INSERT INTO mysql.engine_cost SELECT * FROM mysql.engine_cost_backup; FLUSH OPTIMIZER_COSTS;

=== 验证 ===
EXPLAIN ANALYZE <原SQL>; -- 对比 actual time / query_cost 是否改善
```

## 安全边界
- 本技能安全等级为 modify，但实际变更默认优先 SESSION 级（仅影响当前连接、可即时回滚），不波及实例其他连接
- GLOBAL 级优化器开关/成本模型变更仅作建议输出，须由人工在维护窗口显式授权执行
- 成本模型修改前强制备份原值（mysql.engine_cost_backup），低峰期执行，可完整回滚
- 不修改表结构与数据、不创建/删除索引、不刷新统计信息、不终止会话
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不修改表结构与数据、不执行数据销毁
- 不创建/删除索引（索引创建归 db-mysql-index-design，清理归 db-mysql-index-health）
- 不刷新统计信息（归 db-mysql-stats-refresh）
- 不终止会话、不调整非优化器类参数（buffer pool/连接数等归配置类技能）
- 不自动对全局（GLOBAL）直接生效，全局变更仅输出建议命令
- 不调用其它 Skill、仅按需手动触发

## 版本记录
- 2026-08-17 初版：补齐"优化器"能力支柱中缺失的 optimizer_switch 与 cost model 调优（直方图/统计信息已有 db-mysql-stats-refresh）；遵循标准化 9 字段带引号 YAML 与 README 8 模块。
