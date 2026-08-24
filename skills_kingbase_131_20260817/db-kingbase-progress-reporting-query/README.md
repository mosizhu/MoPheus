# db-kingbase-progress-reporting-query

## 能力简介

Kingbase 长任务进度监控技能。通过 sys_stat_progress_* 系列视图实时查询 VACUUM / VACUUM FULL / CLUSTER / CREATE INDEX / REINDEX / COPY / sys_basebackup 等长任务的执行进度，并按 pid 关联 sys_stat_activity 估算已用时长与完成百分比。用于在重大维护期间避免盲目等待，及时发现卡顿。本技能为纯监控，仅读取系统视图，不终止任务、不修改参数。

## 适用场景

- 大表 VACUUM FULL / CLUSTER 进度观测
- CREATE INDEX CONCURRENTLY / REINDEX 进度观测
- 大批量 COPY 导入进度
- sys_basebackup 搭建备库或备份进度
- 长任务疑似卡顿的排查

## 触发话术

- "这张大表建索引跑到百分之多少了"
- "VACUUM FULL 是不是卡住了，看了下没动静"
- "COPY 导入还有多少没完成"
- "备库搭建的 basebackup 进度到哪里了"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| op_type | string | 否 | all | 任务类型：vacuum/cluster/index/copy/basebackup/all |

## 输出示例

### CREATE INDEX 进度
```
+--------+----------+---------+-----------+-----------+
| relname| phase    | block_pct| tuple_pct | elapsed   |
+--------+----------+---------+-----------+-----------+
| orders | building | 92.10   | 88.40     | 00:05:12  |
+--------+----------+---------+-----------+-----------+
```

### VACUUM 进度
```
+--------+----------+---------+-----------+
| relname| phase    | scan_pct| vacuum_pct|
+--------+----------+---------+-----------+
| logs   | vacuuming| 100.00  | 64.50     |
+--------+----------+---------+-----------+
```

## 安全边界

- 本技能安全等级为 query，纯监控，仅读取 sys_stat_progress_* 与 sys_stat_activity，不影响业务
- 不终止任务、不修改参数、不执行维护命令
- V8R6 早期小版本可能仅支持部分进度视图，查询前建议确认视图存在

## 禁用场景

- 不执行 sys_terminate_backend 终止任务
- 不修改 work_mem / maintenance_work_mem 等参数
- 不执行 VACUUM FULL / CREATE INDEX / CLUSTER / COPY 等维护命令

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
