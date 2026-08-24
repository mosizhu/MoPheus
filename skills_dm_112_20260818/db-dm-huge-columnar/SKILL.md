---

name: "db-dm-huge-columnar"
description: "达梦HUGE列存表管理技能。核心能力：CREATE HUGE TABLE创建列式存储表、列存与普通行存选型对比、分区列存表设计(范围/列表)、轻量建表与可回滚(DROP TABLE)。适用场景：OLAP大宽表、报表与统计分析型高压缩存储、历史冷数据归档、海量明细查询。禁用场景：高频单行UPDATE/DELETE场景、联机交易(OLTP)热表、对列存表做强一致点更新、DROP/TRUNCATE业务表、赋予SYSDBA等高危权限。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 5236
    desc: "达梦实例端口"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 HUGE 列存表管理

管理达梦 HUGE TABLE（列式存储表），用于 OLAP 大宽表、报表聚合与历史冷数据的列存化与高压缩存储。仅执行轻量、可回滚的结构创建，不触碰业务数据。

## 核心能力
- CREATE HUGE TABLE 创建列式存储表
- 列存表 vs 普通行存表选型对比与适用判断
- 分区列存表设计（范围/列表分区键裁剪）
- 列式压缩、区(SECTION)/文件(FILESIZE)参数设置
- 轻量建表，可回滚（DROP TABLE）

## 适用场景
- 报表、统计分析型大宽表（上百列、亿级行）
- 需要高压缩比、低存储成本的历史明细存储
- 冷数据归档（与行存热表分层：热行存 + 冷 HUGE 列存）
- 以列投影、聚合为主的只读分析负载

## 禁用场景
- 高频单行 UPDATE / DELETE 场景（列存不适合行级随机写）
- 联机交易 OLTP 热表、强一致点更新
- 不执行 DROP / TRUNCATE 业务表
- 不赋予 SYSDBA / DBA 等高危权限
- 仅建表等轻量可控变更，自包含、单一职责

## 列存 vs 行存 选型对比

| 维度 | 普通行存表 | HUGE 列存表 |
|---|---|---|
| 存储方式 | 行式（整行连续） | 列式（每列独立段） |
| 压缩比 | 低 | 高（列式相似值压缩） |
| 点查询/单行更新 | 优 | 差（不推荐） |
| 宽表列投影/聚合 | 一般 | 优 |
| 典型负载 | OLTP | OLAP / 报表 |
| 事务一致性 | 强 | 批量加载为主 |

判断原则：写多读少、行级更新频繁 → 行存；只读分析、宽表聚合、海量历史 → HUGE 列存。

## 查询现有 HUGE 列存表

```sql
-- 查询所有 HUGE 表
SELECT OWNER,
       TABLE_NAME,
       HUGE_FLAG,
       PARTITIONED,
       NUM_ROWS,
       LAST_ANALYZED
  FROM DBA_TABLES
 WHERE HUGE_FLAG = 'YES'
   AND OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
 ORDER BY OWNER, TABLE_NAME;

-- 查询 HUGE 表列定义
SELECT COLUMN_NAME,
       DATA_TYPE,
       DATA_LENGTH,
       NULLABLE
  FROM DBA_TAB_COLUMNS
 WHERE OWNER = UPPER('&schema_name')
   AND TABLE_NAME = UPPER('&huge_table_name')
 ORDER BY COLUMN_ID;

-- 查询 HUGE 表分区（如为分区列存表）
SELECT TABLE_NAME,
       PARTITION_NAME,
       PARTITION_POSITION,
       HIGH_VALUE
  FROM DBA_TAB_PARTITIONS
 WHERE TABLE_OWNER = UPPER('&schema_name')
   AND TABLE_NAME = UPPER('&huge_table_name')
 ORDER BY PARTITION_POSITION;
```

## 创建 HUGE 列存表

```sql
-- 创建按时间范围分区的 HUGE 列存表（分析型大宽表）
CREATE HUGE TABLE sales_huge (
  id        BIGINT,
  sale_date DATE,
  region    VARCHAR(20),
  channel   VARCHAR(20),
  cust_no   VARCHAR(30),
  amount    DECIMAL(18,2),
  qty       INT,
  memo      VARCHAR(2000)
)
STORAGE (
  SECTION(1048576),        -- 区大小(行)，默认 65536，越大顺序扫描越好
  FILESIZE(104857600),     -- 单个列文件上限(字节)，此处 100MB
  COMPRESS,                -- 启用列式压缩
  WITH DELTA               -- 允许少量 UPDATE/DELETE(仍不推荐高频)
)
PARTITION BY RANGE (sale_date) (
  PARTITION p2023 VALUES LESS THAN ('2024-01-01'),
  PARTITION p2024 VALUES LESS THAN ('2025-01-01'),
  PARTITION pmax  VALUES LESS THAN (MAXVALUE)
);
```

```sql
-- 不分区的简单列存表（小维表/中等明细）
CREATE HUGE TABLE dim_region_huge (
  region    VARCHAR(20),
  region_name VARCHAR(60),
  remark    VARCHAR(500)
)
STORAGE (
  SECTION(65536),
  FILESIZE(52428800),
  COMPRESS
);
```

> 说明：HUGE 表以批量加载（`INSERT INTO ... SELECT`、外部表加载）为主；分区键优选时间等高频过滤列以触发分区裁剪。

## 批量加载示例

```sql
-- 从行存热表向列存冷表迁移（冷数据归档）
INSERT INTO sales_huge
SELECT id, sale_date, region, channel, cust_no, amount, qty, memo
  FROM sales_row
 WHERE sale_date < TO_DATE('2024-01-01','YYYY-MM-DD');

-- 提交
COMMIT;
```

## 变更前检查清单
1. 确认目标为分析/归档场景，而非 OLTP 高频更新表
2. 确认表名与 SCHEMA 不与现有对象冲突（`SELECT 1 FROM DBA_TABLES WHERE ...`）
3. 确认表空间空间充足（HUGE 段独立）
4. 确认分区键选择利于裁剪（时间/地区等高频过滤列）
5. 确认 SECTION/FILESIZE 与数据量匹配
6. 确认回滚语句（DROP TABLE）已备好
7. 确认不触碰任何业务表数据

## 回滚方案

```sql
-- 回滚：删除新建的列存表（轻量、可恢复前先确认无依赖）
-- 先确认无下游依赖
SELECT * FROM DBA_DEPENDENCIES
 WHERE REFERENCED_NAME = UPPER('&huge_table_name')
   AND REFERENCED_OWNER = UPPER('&schema_name');

-- 确认后执行删除
-- DROP TABLE &schema_name..&huge_table_name;
```

## 安全边界
- 安全等级 modify，仅 CREATE HUGE TABLE 等轻量结构创建
- 禁止 DROP/TRUNCATE 业务表、禁止修改业务数据、禁止授予高危权限
- 任何变更均提供可回滚 DROP TABLE 方案

## 异常处理
- 表已存在（-2103/对象已存在）：先校验 DBA_TABLES，确认非误建后再考虑重命名或放弃
- 表空间不足：评估 DBA_FREE_SPACE，扩容或改表空间后再建
- WITH DELTA 高频更新报错/性能差：列存表不应承载高频 UPDATE/DELETE，回流行存表
- 分区键值越界：确保含 MAXVALUE 默认分区，避免插入失败
- 任何异常中止时，以回滚方案 DROP TABLE 恢复初始态

## 输出模板

```json
{
  "skill": "db-dm-huge-columnar",
  "instance": "<instance_host>:<instance_port>",
  "action": "create_huge_table",
  "status": "ok",
  "result": {
    "table_name": "<schema>.<huge_table_name>",
    "storage": "SECTION=1048576, FILESIZE=104857600, COMPRESS",
    "partitioned": true,
    "partition_key": "sale_date",
    "rollback_sql": "DROP TABLE <schema>.<huge_table_name>;"
  }
}
```
