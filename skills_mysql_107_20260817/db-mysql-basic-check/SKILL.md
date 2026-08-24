---
name: "db-mysql-basic-check"
description: "MySQL基础巡检与健康检查技能（只读）。核心能力：10维度健康指标采集（连接、InnoDB、锁、复制、容量、安全、日志、性能、配置、状态）并对照统一阈值表分级评估（ok/warning/critical），输出结构化巡检报告（Markdown/HTML）。适用场景：实例健康巡检、交付前检查、周期性健康评估、异常项快速定位。禁用场景：不执行任何写操作、不修改配置参数、不执行自动修复脚本、自包含、单一职责、不终止会话，仅采集与报告。"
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
  - name: "report_format"
    type: "string"
    required: false
    default: "markdown"
    desc: "报告格式：markdown/html（可选）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 基础巡检与健康检查

> 以只读方式对 MySQL 实例执行多维度健康巡检：采集健康指标、对照统一阈值表分级评估、输出结构化报告。本技能不修改任何数据或配置，自包含。

## 核心能力
- 单一职责：基础巡检 + 报告。采集 10 维度指标，与统一阈值表比对，输出 ok/warning/critical 分级报告。

## 适用场景
- 实例健康巡检、交付前检查、周期性健康评估、异常项快速定位。

## 禁用场景 / 安全边界
- 不执行任何写操作（INSERT/UPDATE/DELETE/DDL）、不修改配置参数、不执行自动修复脚本。
- 自包含、单一职责，不终止（KILL）会话；仅按需手动触发，单次执行耗时 ≤3s。
- 单条采集失败不影响整体，该维度标记 unknown 后继续；异常时返回结构化提示，不泄露原始报错栈。

## 执行逻辑
1. 连接目标实例（连接失败则记录并跳过，不抛出原始异常栈）。
2. 执行 10 维度只读采集（见下方 SQL）。
3. 逐项对照统一阈值表评估状态：ok / warning / critical / unknown。
4. 按 report_format 输出 Markdown 或 HTML 报告（HTML 仅本地渲染，不引用任何外部资源）。

## 10 维度巡检采集 SQL

```sql
-- 1. 连接使用率
SELECT
    (SELECT COUNT(*) FROM information_schema.processlist) AS current_conn,
    @@max_connections AS max_conn,
    ROUND((SELECT COUNT(*) FROM information_schema.processlist) / @@max_connections * 100, 1) AS usage_pct;

-- 2. 锁等待数
SELECT COUNT(*) AS wait_count FROM sys.innodb_lock_waits;

-- 3. 长事务数（超过60秒）
SELECT COUNT(*) AS long_trx_count
FROM information_schema.innodb_trx
WHERE TIMESTAMPDIFF(SECOND, trx_started, NOW()) > 60;

-- 4. 慢查询总数
SELECT VARIABLE_VALUE AS slow_count FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Slow_queries';

-- 5. 死锁次数
SELECT VARIABLE_VALUE AS deadlock_count FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Innodb_deadlocks';

-- 6. Buffer Pool命中率
SELECT ROUND(
    (1 - (SELECT VARIABLE_VALUE FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Innodb_buffer_pool_reads') /
         (SELECT VARIABLE_VALUE FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Innodb_buffer_pool_read_requests')
    ) * 100, 2
) AS hit_rate;

-- 7. 磁盘临时表比例
SELECT ROUND(
    (SELECT VARIABLE_VALUE FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Created_tmp_disk_tables') /
    NULLIF((SELECT VARIABLE_VALUE FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Created_tmp_tables'), 0) * 100, 2
) AS disk_tmp_pct;

-- 8. 表碎片（data_free > 100MB 的用户表数）
SELECT COUNT(*) AS frag_table_count
FROM information_schema.tables
WHERE data_free > 104857600
  AND table_schema NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys');

-- 9. 无主键表数
SELECT COUNT(*) AS no_pk_count
FROM information_schema.tables t
LEFT JOIN information_schema.table_constraints tc
    ON t.table_schema = tc.table_schema AND t.table_name = tc.table_name AND tc.constraint_type = 'PRIMARY KEY'
WHERE t.table_type = 'BASE TABLE'
  AND t.table_schema NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
  AND tc.constraint_name IS NULL;

-- 10. 复制延迟
SHOW REPLICA STATUS\G  -- 关注 Seconds_Behind_Source / Seconds_Behind_Master
```

## 统一阈值评估表（唯一权威，全部维度按此判定）

| 检查项 | 警告阈值 | 严重阈值 | 评估方向 |
|--------|---------|---------|---------|
| 连接使用率 | 70% | 85% | 越高越危险 |
| 锁等待数 | 1 | 5 | 越高越危险 |
| 长事务数 | 1 | 3 | 越高越危险 |
| 慢查询数 | 10 | 50 | 越高越危险 |
| 死锁次数 | 1 | 5 | 越高越危险 |
| Buffer Pool命中率 | 95% | 90% | 越低越危险 |
| 磁盘临时表比例 | 10% | 25% | 越高越危险 |
| 碎片表数 | 5 | 20 | 越高越危险 |
| 无主键表数 | 5 | 20 | 越高越危险 |
| 复制延迟(秒) | 60 | 300 | 越高越危险 |

## 报告输出模板

```text
# MySQL 巡检报告
> 实例: {instance_host}:{instance_port} | 时间: {timestamp}
> 概览: 共检查 N 项 | 严重 X 项 | 警告 Y 项 | 正常 Z 项

| 检查项 | 当前值 | 状态 | 阈值 |
|--------|--------|------|------|
| 连接使用率 | 78% | warning | 警告>70% 严重>85% |
| Buffer Pool命中率 | 99.2% | ok | 警告<95% 严重<90% |

## 建议
- critical 项：列出当前值与严重阈值，提示需立即处理
- warning 项：列出当前值与警告阈值，提示建议关注
```

## 异常处理
- 单条采集 SQL 失败不影响整体，该维度标记 unknown 后继续其余采集。
- 实例连接失败整体返回明确的连接错误信息，不输出数据库原始异常堆栈。
- 所有输出均为结构化文本，不引用外部资源，单次执行耗时 ≤3s。
