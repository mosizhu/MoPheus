---


name: "db-dm-data-migrate-plan"
description: "达梦大批量数据迁移方案设计技能。核心能力：针对跨实例大批量数据迁移生成方案——dexp/dimp工具迁移、分批策略、一致性校验、失败回滚与割接步骤。适用场景：跨实例大表迁移、历史数据归档、批量数据订正方案设计。禁用场景：不直接执行数据迁移、不修改源端结构、不删除源数据；仅输出方案与步骤，由运维在低峰期、有备份前提下执行。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "src_instance"
    type: "string"
    required: true
    default: ""
    desc: "源达梦实例地址（host:port）"
  - name: "dst_instance"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
  - name: "table_name"
    type: "string"
    required: true
    default: ""
    desc: "目标表名（格式：schema.table）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 大批量数据迁移方案设计

> 针对跨实例大批量数据迁移生成方案：dexp/dimp工具迁移、分批策略、一致性校验、失败回滚与割接步骤。query 级方案，不直接执行。自包含。

## 核心能力
- 单一职责：大批量数据迁移方案设计（工具选型 + 分批 + 校验 + 回滚）。

## 适用场景
- 跨实例大表迁移、历史数据归档、批量数据订正方案设计。

## 禁用场景
- 不直接执行数据迁移、不修改源端结构、不删除源数据。
- 仅输出方案与步骤，由运维在低峰期、有备份前提下执行。

## 前置评估

```sql
-- 源表规模（决定分批大小）
SELECT TABLE_NAME, NUM_ROWS,
       ROUND(BYTES/1024/1024, 2) AS SIZE_MB
  FROM DBA_TABLES T
  JOIN DBA_SEGMENTS S ON S.SEGMENT_NAME = T.TABLE_NAME
 WHERE T.TABLE_NAME = '<table>';

-- 是否存在自增/唯一键（分批游标依据）
SELECT INDEX_NAME, COLUMN_NAME, UNIQUENESS
  FROM DBA_INDEXES I
  JOIN DBA_IND_COLUMNS C ON I.INDEX_NAME = C.INDEX_NAME
 WHERE I.TABLE_NAME = '<table>'
 ORDER BY I.INDEX_NAME, C.COLUMN_POSITION;
```

## 方案A：dexp/dimp逻辑导出导入（中小表）

```bash
# 仅输出命令，不执行
# 步骤1: 源端导出
dexp USERID=SYSDBA/pwd@<src>:5236 \
  FILE=<table>.dmp \
  TABLES=(<schema>.<table>) \
  ROWS=Y INDEXES=Y TRIGGERS=Y \
  LOG=<table>_export.log

# 步骤2: 传输到目标端
scp <table>.dmp <dst>:/data/migrate/

# 步骤3: 目标端导入
dimp USERID=SYSDBA/pwd@<dst>:5236 \
  FILE=/data/migrate/<table>.dmp \
  TABLES=(<schema>.<table>) \
  ROWS=Y INDEXES=Y TRIGGERS=Y \
  IGNORE=Y \
  LOG=<table>_import.log
```

## 方案B：DBLINK跨实例迁移（中等表）

```sql
-- 仅输出命令，不执行
-- 步骤1: 在目标端创建DBLINK
CREATE DBLINK DBLINK_SRC
  CONNECT TO <user> IDENTIFIED BY <pwd>
  USING '<src>:5236';

-- 步骤2: 分批迁移（按主键范围）
INSERT INTO <schema>.<table> SELECT * FROM <schema>.<table>@DBLINK_SRC
  WHERE id BETWEEN 1 AND 100000;
COMMIT;
-- 循环推进范围直至覆盖全量

-- 步骤3: 校验
SELECT COUNT(*) FROM <schema>.<table>@DBLINK_SRC;
SELECT COUNT(*) FROM <schema>.<table>;
```

## 方案C：dexp分片并行导出（大表）

```bash
# 仅输出命令，不执行
# 按条件分片导出
dexp USERID=SYSDBA/pwd@<src>:5236 \
  FILE=<table>_p1.dmp \
  TABLES=(<schema>.<table>) \
  QUERY="WHERE id BETWEEN 1 AND 10000000" \
  ROWS=Y PARALLEL=4

dexp USERID=SYSDBA/pwd@<src>:5236 \
  FILE=<table>_p2.dmp \
  TABLES=(<schema>.<table>) \
  QUERY="WHERE id BETWEEN 10000001 AND 20000000" \
  ROWS=Y PARALLEL=4

# 各分片并行dimp导入
```

## 一致性校验

| 方式 | 命令（输出） | 说明 |
|------|------------|------|
| 行数核对 | `SELECT COUNT(*) FROM <schema>.<table>;` 双侧对比 | 粗校验 |
| DBMS_STATS | `SELECT TABLE_NAME, NUM_ROWS FROM DBA_TABLES WHERE TABLE_NAME='<table>';` | 统计信息对比 |
| 抽样校验 | `SELECT * FROM <schema>.<table> SAMPLE(1);` 双侧对比 | 1%抽样 |
| 主键范围 | `SELECT MIN(id), MAX(id), COUNT(*) FROM <schema>.<table>;` | 范围+数量 |

## 回滚与割接

| 阶段 | 动作 | 回滚 |
|------|------|------|
| 迁移前 | 全量备份源端 | 可随时恢复 |
| 迁移中 | 分批执行，记录断点 | 中断后从断点续传 |
| 校验 | 双侧行数/抽样对比 | 不一致则重迁差异 |
| 割接 | 停写源→校验→切读流量 | 切回源端（保留源数据不删） |

> 红线：迁移/订正完成并校验一致前，不删除源端数据。

## 异常处理
- 本技能仅生成方案，不直接执行、不暴露报错栈。
- 强调执行前必须备份、低峰期、监控复制延迟与负载。
