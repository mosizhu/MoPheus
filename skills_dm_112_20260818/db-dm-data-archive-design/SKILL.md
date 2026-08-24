---


name: "db-dm-data-archive-design"
description: "达梦数据归档与冷热分离方案设计技能。核心能力：设计数据归档与冷热分离方案，覆盖归档策略（定时/触发式）、分区交换（ALTER TABLE EXCHANGE PARTITION）、压缩归档表、时序数据轮转、大表瘦身路线，评估对查询与备份的影响。适用场景：历史订单/日志等大表膨胀、查询变慢、备份窗口过长、需冷热分离。禁用场景：仅产出归档方案与操作步骤草案，不连接数据库执行DELETE/PURGE/分区交换等写操作；不删除任何业务数据。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
  - name: "table_name"
    type: "string"
    required: true
    default: ""
    desc: "待归档的表名（可含schema）"
  - name: "archive_condition"
    type: "string"
    required: true
    default: ""
    desc: "归档条件，如 create_time < '2024-01-01'"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 数据归档与冷热分离方案设计

> 设计数据归档与冷热分离方案，覆盖归档策略、分区交换、压缩归档表、时序轮转与大表瘦身路线。query 级，不执行写操作。自包含。

## 核心能力
- 单一职责：大表 + 归档条件 → 归档/冷热分离方案 + 大表瘦身路线。

## 适用场景
- 历史订单/日志等大表膨胀、查询变慢、备份窗口过长；
- 需冷热分离、历史数据下线到归档表；
- 大表瘦身（碎片整理、压缩）规划。

## 禁用场景
- 不连接数据库执行 DELETE / PURGE / 分区交换等写操作；
- 不删除任何业务数据（归档前必备份校验）；
- 仅按需手动触发。

## 一、现状采集（只读查询）

```sql
-- 表大小与行数
SELECT TABLE_NAME, NUM_ROWS,
       ROUND(BYTES/1024/1024, 2) AS SIZE_MB
  FROM DBA_TABLES T
  JOIN DBA_SEGMENTS S ON S.SEGMENT_NAME = T.TABLE_NAME
 WHERE T.TABLE_NAME = '<table>';

-- 命中归档条件的数据量估算
SELECT COUNT(*) AS ARCHIVE_ROWS
  FROM <schema>.<table>
 WHERE <archive_condition>;

-- 是否已分区
SELECT TABLE_NAME, PARTITIONING_TYPE, PARTITION_COUNT
  FROM DBA_PART_TABLES
 WHERE TABLE_NAME = '<table>';

-- 分区明细（如已分区）
SELECT PARTITION_NAME, NUM_ROWS, TABLESPACE_NAME
  FROM DBA_TAB_PARTITIONS
 WHERE TABLE_NAME = '<table>'
 ORDER BY PARTITION_POSITION;
```

## 二、归档策略设计

| 策略 | 适用场景 | 特点 |
|------|---------|------|
| 定时归档 | 按月/季规律冷数据 | 定时任务自动触发，按时间范围批量归档 |
| 触发式归档 | 状态完结超N天 | 满足条件进入归档流，实时性更好 |
| 分区交换归档 | 已按时间分区的大表 | ALTER TABLE EXCHANGE PARTITION，秒级完成 |
| 时序轮转 | 日志类固定保留周期 | 滚动DROP最老分区+新增分区 |

## 三、分区交换方案（推荐，已分区表）

```sql
-- 草案：将冷分区交换到归档表（仅步骤，不执行）
-- 步骤1: 创建与原表结构一致的归档表（含压缩）
CREATE TABLE <table>_archive_2023
  COMPRESS
  AS SELECT * FROM <table> WHERE 1=0;

-- 步骤2: 交换分区
ALTER TABLE <table>
  EXCHANGE PARTITION P2023
  WITH TABLE <table>_archive_2023
  INCLUDING INDEXES;

-- 步骤3: 校验行数
SELECT COUNT(*) FROM <table>_archive_2023;
SELECT COUNT(*) FROM <table> PARTITION (P2023);

-- 步骤4: 归档表迁移到历史库或廉价存储表空间
ALTER TABLE <table>_archive_2023
  MOVE TABLESPACE ARCHIVE_TS;
```

- 评估分区键选择（时间列）、分区粒度（按月/季）、交换前后索引一致性。

## 四、时序数据轮转方案

```sql
-- 草案：日志表滚动轮转（仅步骤，不执行）
-- 步骤1: 新增当月分区
ALTER TABLE t_log ADD PARTITION P202603
  VALUES LESS THAN (TO_DATE('2026-04-01','YYYY-MM-DD'));

-- 步骤2: 归档并删除超过保留期的分区
ALTER TABLE t_log DROP PARTITION P202501;
-- 注意: DROP PARTITION前必须确认已备份
```

## 五、冷热分层与大表瘦身

- 热数据留高性能表空间，冷数据迁归档表空间（压缩）；
- 瘦身：归档后重建统计信息（`SP_ANALYZE_TABLE`）、碎片整理（`ALTER TABLE ... MOVE`）、压缩表（`COMPRESS`）；
- 评估对查询与备份窗口的影响。

## 输出格式

```
=== 达梦归档方案：<schema>.<table> ===
归档条件：create_time < '2024-01-01'（预估 5000万行 / 120 GB）
策略：分区交换归档（按月分区，EXCHANGE PARTITION）
归档目标：<table>_archive_2023（压缩表，ARCHIVE_TS表空间）
瘦身：归档后 SP_ANALYZE_TABLE 重建统计，ALTER TABLE MOVE 碎片整理
影响：热查询不变，备份窗口预计缩短 50%
=== 步骤草案（建议，不执行） ===
1. 备份待归档分区；2. 创建归档表；3. 交换分区；4. 校验行数；5. 迁移归档表；6. 重建统计
```

## 异常处理
- 表不存在：返回 `{status:error, code:TABLE_NOT_FOUND}`。
- 归档条件非法：返回 `{status:error, code:PARAM_INVALID}`。
- 捕获异常仅输出结构化错误提示，禁止泄露原始报错栈。
