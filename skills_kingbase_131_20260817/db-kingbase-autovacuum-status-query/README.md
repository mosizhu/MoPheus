# db-kingbase-autovacuum-status-query

## 能力简介

Kingbase 自动清理(autovacuum)状态监控技能。提供运行中的 autovacuum/vacuum 任务查询、VACUUM 实时进度(sys_stat_progress_vacuum)、死元组堆积 TOP 表、autovacuum 关键参数与触发阈值评估等能力。autovacuum 不及时会导致表/索引膨胀、统计信息过期并抬高 XID 回卷风险，本技能聚焦膨胀预警与清理活跃度观测。本技能为纯监控，仅读取系统视图，不执行 VACUUM/ANALYZE。

## 适用场景

- 表膨胀/索引膨胀预警（死元组堆积 TOP 表）
- autovacuum 长时间未触发或不及时的排查
- 大表 VACUUM 进度实时观测
- 评估某表是否已达到 autovacuum 触发阈值

## 触发话术

- "哪些表死元组堆积最严重，是不是该膨胀了"
- "autovacuum 为什么一直没清理这张表"
- "帮我看下当前正在跑的 vacuum 进度"
- "这张表什么时候会触发 autovacuum"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| db_name | string | 否 | - | 目标数据库名（默认当前库） |
| schema_name | string | 否 | public | Schema名称 |

## 输出示例

### 死元组堆积 TOP 表
```
+----------------+-----------+-----------+---------------+-----------+
| relname        | n_live_tup| n_dead_tup| dead_ratio_pct| size      |
+----------------+-----------+-----------+---------------+-----------+
| orders         | 1200000   | 480000    | 40.00         | 320 MB    |
| audit_log      | 800000    | 200000    | 25.00         | 180 MB    |
+----------------+-----------+-----------+---------------+-----------+
```

### VACUUM 进度
```
+--------+----------+---------+-----------+-----------+
| relname| phase    | scan_pct| vacuum_pct| elapsed   |
+--------+----------+---------+-----------+-----------+
| orders | scanning | 78.50   | 12.30     | 00:03:21  |
+--------+----------+---------+-----------+-----------+
```

## 安全边界

- 本技能安全等级为 query，纯监控，仅读取 sys_stat_activity / sys_stat_progress_vacuum / sys_stat_user_tables，不影响业务
- 不执行 VACUUM / ANALYZE，不修改 autovacuum 参数
- 死元组统计基于累计值，建议结合历史趋势综合分析

## 禁用场景

- 不执行 VACUUM / VACUUM FULL / ANALYZE
- 不修改 autovacuum_* 参数
- 不终止 autovacuum worker 进程

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
