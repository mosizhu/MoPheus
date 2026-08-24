---
name: "db-mysql-capacity-status-query"
description: "MySQL容量与存储空间状态查询技能。核心能力：只读查询各库/表大小排名、表空间占用、自增ID使用率预警、表碎片率、无主键表与分区分布，并给出空间优化与Binlog清理的评估建议。适用场景：用户询问空间使用、表膨胀、自增列即将耗尽、磁盘增长趋势、Binlog空间评估时触发。禁用场景：不执行任何数据删除、不执行表空间收缩（OPTIMIZE/ALTER ENGINE）、不执行分区合并、不执行任何参数修改或PURGE BINLOG等写操作；仅输出评估结论与建议命令，Binlog清理实际执行归db-mysql-binlog-manage统一owner。"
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
  - name: "schema_name"
    type: "string"
    required: false
    default: ""
    desc: "指定数据库名（可选，为空则查全部）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 容量与存储空间状态查询

本技能为只读查询技能，采集 MySQL 实例的容量与存储状态，定位空间消耗者并给出优化评估建议。轻量化、通用化、不依赖其他 Skill，不执行任何写操作。

## 核心能力
- 只读定位空间问题与生成优化评估建议（不执行变更）

## 适用场景
- 用户询问空间使用、表膨胀、自增列即将耗尽、磁盘增长趋势、Binlog 空间评估时

## 禁用场景 / 安全边界
- 不执行数据删除、表空间收缩（OPTIMIZE/ALTER ENGINE）、分区合并
- 不执行任何参数修改或 PURGE BINLOG；Binlog 清理实际执行归 db-mysql-binlog-manage
- 不调用其他 Skill，低耦合、自包含；仅按需手动触发，仅输出评估与建议命令

## 一、推理框架：空间问题诊断链

```
用户报告空间不足/表膨胀/性能下降
    |
    v
[步骤1] 采集全局空间分布 → 定位最大消耗者
    | 数据库级别 → 进入步骤2
    | 表级别 → 进入步骤3
    v
[步骤2] 数据库大小排名 → 识别异常增长库
    | 增长异常 → 检查binlog/relaylog/临时文件（仅评估）
    | 正常 → 进入步骤3
    v
[步骤3] 表级别分析 → 碎片率/死行/索引膨胀
    | 碎片率高 → 建议评估OPTIMIZE或重建（仅建议）
    | 自增接近上限 → 预警并建议方案
    | 无主键 → 建议添加主键（仅建议）
    v
[步骤4] 生成空间优化评估建议报告（不执行）
```

## 二、空间优化与 Binlog 清理评估（仅评估，不执行）

> 本章节仅做只读评估与建议产出，遵循「轻量化、只读、不执行」原则。所有处置命令以建议形式输出，由 DBA 在维护窗口人工执行。

### 2.1 评估前只读核查（供人工判断就绪度）

```sql
-- 实例状态
SHOW STATUS LIKE 'Uptime';
-- 连接数
SHOW STATUS LIKE 'Threads_connected';
-- 活跃事务
SELECT COUNT(*) FROM information_schema.innodb_trx WHERE trx_state='RUNNING';
```

### 2.2 Binlog 过期清理评估（仅评估不执行）

```sql
-- 查看Binlog列表与大小
SHOW BINARY LOGS;
-- 查看当前正在写入的Binlog
SHOW MASTER STATUS;
-- 查看Binlog过期时间设置
SHOW VARIABLES LIKE 'binlog_expire_logs_seconds';
SHOW VARIABLES LIKE 'expire_logs_days';
```

**评估结论输出**：统计 Binlog 占用空间、判断保留天数是否合理（建议 ≥3 天以满足复制与恢复）。
**建议命令（由 DBA 执行，本技能不执行）**：
```sql
-- 调整保留时间（MySQL 8.0）
-- SET PERSIST binlog_expire_logs_seconds = 259200;
-- 手动清理指定Binlog之前的数据（谨慎，需确认无副本依赖）
-- PURGE BINARY LOGS TO 'mysql-bin.000123';
-- PURGE BINARY LOGS BEFORE '2026-07-20 00:00:00';
```
> 注：实际 PURGE / 参数修改执行统一归 db-mysql-binlog-manage 技能 owner，本技能仅评估并给出建议命令。

### 2.3 表碎片整理评估（仅评估）

```sql
-- 查看碎片率高的表（>30%）
SELECT
    table_schema,
    table_name,
    ROUND(data_free / 1024 / 1024, 2) AS free_mb,
    ROUND(data_free / (data_length + index_length) * 100, 2) AS frag_pct
FROM information_schema.tables
WHERE data_free > 104857600 -- >100MB碎片
  AND data_length > 0
ORDER BY data_free DESC;
```

**建议命令（由 DBA 执行，本技能不执行）**：小表（<1GB）可考虑 `OPTIMIZE TABLE`；大表建议使用 pt-online-schema-change 或 gh-ost 在线重建。本技能仅作为评估建议输出，不自动执行。

### 2.4 核验查询（供人工核对）

```sql
SHOW BINARY LOGS;
SHOW VARIABLES LIKE 'binlog_expire_logs%';
SHOW VARIABLES LIKE 'expire_logs_days';
```

## 三、数据库大小排名

```sql
SELECT
    table_schema,
    ROUND(SUM(data_length) / 1024 / 1024, 2) AS data_mb,
    ROUND(SUM(index_length) / 1024 / 1024, 2) AS index_mb,
    ROUND(SUM(data_length + index_length) / 1024 / 1024, 2) AS total_mb,
    COUNT(*) AS table_count
FROM information_schema.tables
WHERE table_schema NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
GROUP BY table_schema
ORDER BY total_mb DESC;
```

## 四、表大小排名

```sql
SELECT
    table_schema,
    table_name,
    ROUND(data_length / 1024 / 1024, 2) AS data_mb,
    ROUND(index_length / 1024 / 1024, 2) AS index_mb,
    ROUND((data_length + index_length) / 1024 / 1024, 2) AS total_mb,
    table_rows
FROM information_schema.tables
WHERE table_schema NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
ORDER BY total_mb DESC
LIMIT 20;
```

## 五、自增列使用率预警

```sql
SELECT
    table_schema,
    table_name,
    column_name,
    data_type,
    column_type,
    auto_increment,
    CASE
        WHEN data_type = 'tinyint' THEN 127
        WHEN data_type = 'smallint' THEN 32767
        WHEN data_type = 'mediumint' THEN 8388607
        WHEN data_type = 'int' THEN 2147483647
        WHEN data_type = 'bigint' THEN 9223372036854775807
    END AS max_value,
    ROUND(auto_increment /
        CASE
            WHEN data_type = 'tinyint' THEN 127
            WHEN data_type = 'smallint' THEN 32767
            WHEN data_type = 'mediumint' THEN 8388607
            WHEN data_type = 'int' THEN 2147483647
            WHEN data_type = 'bigint' THEN 9223372036854775807
        END * 100, 2
    ) AS usage_pct
FROM information_schema.columns
WHERE extra = 'auto_increment'
  AND table_schema NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
ORDER BY usage_pct DESC;
```

### 自增耗尽推理

| 使用率 | 风险等级 | 建议 |
|--------|---------|------|
| < 50% | 低 | 正常监控 |
| 50%-80% | 中 | 关注增长趋势，规划扩容 |
| 80%-95% | 高 | 紧急：考虑改为 bigint 或分表 |
| > 95% | 极高 | 立即处理：修改列类型或重构（由 DBA 在低峰期人工执行，不在本技能范围内） |

## 六、无主键表检测

```sql
SELECT
    t.table_schema,
    t.table_name,
    t.engine,
    t.table_rows
FROM information_schema.tables t
LEFT JOIN information_schema.table_constraints tc
    ON t.table_schema = tc.table_schema
   AND t.table_name = tc.table_name
   AND tc.constraint_type = 'PRIMARY KEY'
WHERE t.table_type = 'BASE TABLE'
  AND t.table_schema NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
  AND tc.constraint_name IS NULL
ORDER BY t.table_rows DESC;
```

## 七、表空间与碎片分析

```sql
SELECT
    table_schema,
    table_name,
    table_rows,
    ROUND(data_length / 1024 / 1024, 2) AS data_mb,
    ROUND(index_length / 1024 / 1024, 2) AS index_mb,
    ROUND(data_free / 1024 / 1024, 2) AS free_mb,
    ROUND(data_free / (data_length + index_length) * 100, 2) AS fragmentation_pct
FROM information_schema.tables
WHERE table_schema NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
  AND data_free > 0
ORDER BY fragmentation_pct DESC;
```

### 碎片整理推理

| 碎片率 | 风险等级 | 建议操作 |
|--------|---------|---------|
| < 10% | 低 | 无需处理 |
| 10%-30% | 中 | 可在维护窗口 OPTIMIZE（建议命令，由 DBA 执行） |
| > 30% | 高 | 建议重建表释放空间（建议命令，由 DBA 执行） |

## 八、分区表分析

```sql
SELECT
    table_schema,
    table_name,
    partition_name,
    partition_method,
    partition_expression,
    table_rows,
    ROUND(data_length / 1024 / 1024, 2) AS data_mb
FROM information_schema.partitions
WHERE partition_name IS NOT NULL
  AND table_schema NOT IN ('information_schema', 'mysql', 'performance_schema', 'sys')
ORDER BY table_schema, table_name, partition_name;

SELECT
    table_schema,
    table_name,
    COUNT(*) AS partition_count,
    SUM(table_rows) AS total_rows,
    ROUND(SUM(data_length) / 1024 / 1024, 2) AS total_mb
FROM information_schema.partitions
WHERE partition_name IS NOT NULL
GROUP BY table_schema, table_name
ORDER BY total_mb DESC;
```

## 九、数据冷热分析

```sql
SELECT
    OBJECT_SCHEMA AS table_schema,
    OBJECT_NAME AS table_name,
    COUNT_READ AS read_ops,
    COUNT_WRITE AS write_ops,
    SUM_TIMER_WAIT / 1000000000000 AS total_wait_sec
FROM performance_schema.table_io_waits_summary_by_table
WHERE OBJECT_SCHEMA NOT IN ('mysql', 'performance_schema', 'sys')
ORDER BY (COUNT_READ + COUNT_WRITE) DESC
LIMIT 20;
```

## 十、空间优化决策树

```
disk使用率 > 85%?
    |
    +-- 是 → 是数据目录还是binlog?
    |       |
    |       +-- binlog → 评估清理过期binlog（建议命令，归db-mysql-binlog-manage执行）
    |       +-- 数据 → 找出最大表
    |               |
    |               +-- 有历史数据 → 归档或分区（评估建议）
    |               +-- 碎片高 → 建议OPTIMIZE（建议命令，由DBA执行）
    |               +-- 有冗余索引 → 建议删除冗余索引（建议命令，由DBA执行）
    |
    +-- 否 → 定期检查，无需紧急处理
```

## 十一、异常处理与边界
- 本技能为只读查询技能，所有查询统一封装异常捕获，捕获连接/权限/语法异常后返回结构化错误（错误码+中文说明），不对外暴露原始堆栈。
- 连接失败：返回 `{status:error, code:CONN_FAIL, message:"无法连接实例，请检查地址/端口/账号"}`。
- 权限不足：返回 `{status:error, code:PERM_DENY, message:"当前账号缺少查询权限"}`。
- 其余异常：返回 `{status:error, code:UNKNOWN, message:"查询执行异常，请联系DBA"}`，原始异常仅在内部日志留痕。
- 本技能不执行任何变更操作，仅输出评估结论与建议命令（如 OPTIMIZE / PURGE / 参数调整），由相关 owner 技能或 DBA 在授权后执行。
