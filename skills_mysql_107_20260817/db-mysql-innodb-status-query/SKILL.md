---
name: "db-mysql-innodb-status-query"
description: "MySQL InnoDB引擎状态查询技能（只读）。核心能力：查询Buffer Pool命中率与使用详情、Redo Log配置与使用率、行锁统计、检查点与LSN状态及InnoDB关键参数基线。适用场景：Buffer Pool命中率低、检查点压力、Redo Log等待、行锁冲突、引擎运行状态检查时触发。禁用场景：不修改任何InnoDB参数（如innodb_buffer_pool_size/io_capacity）、不执行Buffer Pool预热、不执行Redo Log切换、不修改事务隔离级别或间隙锁配置；事务隔离级别与间隙锁以 db-mysql-lock-status-query 为权威，本技能仅交叉引用；自包含、单一职责。"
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
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL InnoDB 引擎状态查询

> 只读查询 InnoDB 引擎运行状态：Buffer Pool、Redo Log、行锁、检查点与 LSN、关键参数基线。事务隔离级别与间隙锁相关内容以 db-mysql-lock-status-query 为权威，本技能仅交叉引用。本技能自包含。

## 核心能力
- 单一职责：InnoDB 引擎状态查询。

## 适用场景
- Buffer Pool 命中率低、检查点压力、Redo Log 等待、行锁冲突、引擎运行状态检查。

## 禁用场景 / 安全边界
- 不修改任何 InnoDB 参数（innodb_buffer_pool_size / innodb_io_capacity 等）、不执行 Buffer Pool 预热、不执行 Redo Log 切换。
- 事务隔离级别与间隙锁以 db-mysql-lock-status-query 为权威，本技能不重复展开、不修改。
- 仅按需手动触发，单次执行耗时 ≤3s，无第三方依赖、无外部资源引用。

## InnoDB状态总览

```sql
SHOW ENGINE INNODB STATUS;
```

## Buffer Pool分析

```sql
-- Buffer Pool命中率
SELECT ROUND(
    (1 - (SELECT SUM(VARIABLE_VALUE) FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Innodb_buffer_pool_reads') /
         (SELECT SUM(VARIABLE_VALUE) FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Innodb_buffer_pool_read_requests')
    ) * 100, 2
) AS 'Buffer Pool命中率(%)';

-- 各实例状态
SELECT POOL_ID, POOL_SIZE, FREE_BUFFERS, DATABASE_PAGES, OLD_DATABASE_PAGES,
       ROUND(PAGES_MADE_YOUNG / (PAGES_MADE_YOUNG + PAGES_NOT_MADE_YOUNG) * 100, 2) AS '年轻页比例(%)'
FROM information_schema.innodb_buffer_pool_stats;
```

| 指标 | 正常范围 | 异常判断 | 方向 |
|------|---------|---------|------|
| 命中率 | > 95% | < 90% | 增大 innodb_buffer_pool_size（参考） |
| 空闲页 | > 10% | < 5% | Buffer Pool 不足 |
| 脏页比例 | < 75% | > 90% | 检查点压力或写性能问题 |
| young比例 | 60-80% | < 50% | 全表扫描过多，污染 Buffer Pool |

## Redo Log分析

```sql
SHOW VARIABLES LIKE 'innodb_log_file%';
SHOW VARIABLES LIKE 'innodb_redo_log_capacity';
SHOW VARIABLES LIKE 'innodb_log_buffer_size';
SHOW VARIABLES LIKE 'innodb_flush_log_at_trx_commit';
SHOW STATUS LIKE 'Innodb_os_log%';
SHOW STATUS LIKE 'Innodb_log_waits';
```

| 指标 | 正常 | 异常 | 方向 |
|------|------|------|------|
| log_waits | 0 | > 0 | 增大 innodb_log_buffer_size（参考） |
| checkpoint age | < 75% log容量 | > 75% | 增大 log 文件或优化写入 |
| flush_log_at_trx_commit | 生产=1 | =0或2 | 0=不安全快；2=折中 |

## 行锁统计

```sql
SHOW STATUS LIKE 'Innodb_row_lock_waits';
SHOW STATUS LIKE 'Innodb_row_lock_current_waits';
SHOW STATUS LIKE 'Innodb_row_lock_time';
SHOW STATUS LIKE 'Innodb_row_lock_time_avg';
SHOW STATUS LIKE 'Innodb_row_lock_time_max';
SHOW STATUS LIKE 'Innodb_rows%';
```

## 检查点与LSN

```sql
-- 在 SHOW ENGINE INNODB STATUS 中查看：
-- Log sequence number、Log flushed up to、Pages flushed up to、Last checkpoint at
-- 若 (Log sequence number - Last checkpoint at) 接近 log 容量 → 检查点压力
```

## InnoDB参数调优基线（参考，不执行变更）

| 参数 | 推荐值 | 判断逻辑 |
|------|--------|---------|
| innodb_buffer_pool_size | 物理内存50-75% | 命中率<95%则增大 |
| innodb_buffer_pool_instances | 8-64 | 大BP时增加，减少争用 |
| innodb_log_file_size | 512MB-2GB | checkpoint频率过高则增大 |
| innodb_log_buffer_size | 16-64MB | log_waits>0则增大 |
| innodb_flush_log_at_trx_commit | 生产=1 | 1=安全，2=折中，0=高性能 |
| innodb_flush_method | O_DIRECT | 避免双缓冲 |
| innodb_io_capacity | SSD=2000+ | 根据磁盘IOPS调整 |
| innodb_read_io_threads / write_io_threads | 4-16 | 高并发时增加 |

## 交叉引用
- 事务隔离级别、间隙锁、MDL 锁、死锁分析：见 db-mysql-lock-status-query（权威技能）。

## 异常处理
- 统一入口封装异常捕获，返回结构化错误（错误码+中文说明），不暴露原始堆栈。
- 连接失败：返回无法连接实例提示；权限不足：返回缺少查询权限提示。
