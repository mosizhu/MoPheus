---
name: "db-mysql-qps-monitor"
description: "MySQL实时性能指标采集技能（只读）。核心能力：实时采集 QPS/TPS、连接数与线程数、Buffer Pool 命中率、InnoDB 行操作计数、临时表/排序/连接内存使用等运行指标并结构化展示。适用场景：性能指标实时监控、资源使用率检查、运行态快照采集。禁用场景：不修改任何配置参数（不执行 SET GLOBAL/SET PERSIST）、不终止（KILL）会话、不触发告警、巡检与故障应急由专用技能负责，本技能不调用其他 Skill，仅产出只读采集结果，自包含、单一职责。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "metric_type"
    type: "string"
    required: false
    default: ""
    desc: "指标类型：qps/tps/connection/buffer/memory（可选，为空则全量采集）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 实时性能监控

> 负责 MySQL 运行态指标的只读采集与展示：QPS/TPS、连接数/线程数、Buffer Pool 命中率、InnoDB 行操作计数、临时表/排序/连接内存使用。本技能仅采集与展示，不修改任何配置，自包含。

## 核心能力
- 单一职责：实时性能指标采集与展示。

## 适用场景
- 性能指标实时监控、资源使用率检查、运行态快照采集。

## 禁用场景 / 安全边界
- 不修改任何配置参数（不执行 SET GLOBAL / SET PERSIST），不终止（KILL）会话，不触发告警通知。
- 巡检与故障应急由专用技能负责，本技能不调用其他 Skill，仅产出只读采集结果，自包含、单一职责。
- 仅按需手动触发，单次执行耗时 ≤3s，无第三方依赖、无外部资源引用。

## 执行逻辑
1. 按 metric_type 过滤本次采集的指标类别（为空则全量）。
2. 执行下方只读采集 SQL，获取当前指标快照。
3. 结构化展示指标值，给出与基线表的对照状态。

## QPS/TPS 监控

```sql
-- 查看总查询数
SHOW GLOBAL STATUS LIKE 'Queries';

-- 查看各类操作次数
SHOW GLOBAL STATUS LIKE 'Com_%';

-- 查看事务相关
SHOW GLOBAL STATUS LIKE 'Com_commit';
SHOW GLOBAL STATUS LIKE 'Com_rollback';

-- 计算QPS（需两次采样）
-- 第一次：SHOW GLOBAL STATUS LIKE 'Queries';
-- 等待1秒
-- 第二次：SHOW GLOBAL STATUS LIKE 'Queries';
-- QPS = (第二次 - 第一次) / 间隔秒数
```

## 资源监控

```sql
-- InnoDB IO统计
SHOW GLOBAL STATUS LIKE 'Innodb_data%';
SHOW GLOBAL STATUS LIKE 'Innodb_log_writes';
SHOW GLOBAL STATUS LIKE 'Innodb_os_log_written';

-- 临时表使用情况
SHOW GLOBAL STATUS LIKE 'Created_tmp%';

-- 表锁情况
SHOW GLOBAL STATUS LIKE 'Table_locks%';

-- 行锁情况
SHOW GLOBAL STATUS LIKE 'Innodb_row_lock%';
```

## 连接与 Buffer Pool 快照

```sql
-- 连接与线程
SHOW GLOBAL STATUS LIKE 'Threads_connected';
SHOW GLOBAL STATUS LIKE 'Threads_running';
SHOW GLOBAL STATUS LIKE 'Max_used_connections';

-- Buffer Pool命中率
SELECT ROUND(
    (1 - (SELECT VARIABLE_VALUE FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Innodb_buffer_pool_reads') /
         (SELECT VARIABLE_VALUE FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Innodb_buffer_pool_read_requests')
    ) * 100, 2
) AS hit_rate;
```

## 性能指标基线

| 指标 | 正常范围 | 警告阈值 | 严重阈值 |
|------|---------|---------|---------|
| 连接使用率 | < 60% | > 60% | > 80% |
| Buffer Pool命中率 | > 95% | < 95% | < 90% |
| 磁盘临时表比例 | < 10% | > 10% | > 25% |
| 慢查询数 | < 10/小时 | > 10/小时 | > 100/小时 |
| 死锁次数 | 0 | > 0 | > 10/天 |
| 锁等待数 | 0 | > 0 | > 5 |

## 异常处理
- 若查询执行失败，捕获异常并提示用户检查实例连接与查看权限，不向上抛出原始堆栈信息。
- 本技能以只读采集与展示为主，不涉及任何配置变更。
