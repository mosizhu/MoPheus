---
name: "db-mysql-data-migrate-plan"
description: "MySQL大批量数据迁移/订正方案设计技能（只读方案）。核心能力：针对跨实例大批量数据迁移或订正生成方案——分批策略、传输方式（mysqldump/INSERT...SELECT/pt-archiver）、一致性校验（pt-table-checksum/checksum对比）、失败回滚与割接步骤。适用场景：跨实例大表迁移、历史数据归档、批量数据订正方案设计。禁用场景：不直接执行数据迁移/订正（不运行mysqldump/INSERT SELECT/pt-archiver）、不修改源端结构、不删除源数据；仅输出方案与步骤，由运维在低峰期、有备份前提下执行。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "src_instance"
    type: "string"
    required: true
    default: ""
    desc: "源MySQL实例地址（host:port）"
  - name: "dst_instance"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "table_name"
    type: "string"
    required: true
    default: ""
    desc: "目标表名（格式：schema.table）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 大批量数据迁移 / 订正方案设计

> 针对跨实例大批量数据迁移或订正生成方案：分批策略、传输方式、一致性校验、失败回滚与割接步骤。本技能为 query 级方案，不直接执行。自包含。

## 核心能力
- 单一职责：大批量数据迁移 / 订正方案设计（分批 + 校验 + 回滚）。

## 适用场景
- 跨实例大表迁移、历史数据归档、批量数据订正方案设计。

## 禁用场景 / 安全边界
- 不直接执行数据迁移/订正（不运行 mysqldump/INSERT SELECT/pt-archiver）、不修改源端结构、不删除源数据。
- 仅输出方案与步骤，由运维在低峰期、有备份前提下执行；单次生成耗时 ≤3s。

## 前置评估
```sql
-- 源表规模（决定分批大小）
SELECT table_name, table_rows,
       ROUND((data_length+index_length)/1024/1024,2) AS size_mb
FROM information_schema.tables
WHERE table_schema='<schema>' AND table_name='<table>';

-- 是否存在自增/唯一键（分批游标依据）
SHOW INDEX FROM <schema>.<table>;
```

## 方案A：同构小表（mysqldump 直导）
```bash
# 仅输出命令，不执行
mysqldump --single-transaction -h<src> -u<user> -p<pwd> <schema> <table> \
  | mysql -h<dst> -u<user> -p<pwd> <schema>
```

## 方案B：大表分批（pt-archiver，边迁边清可选）
```bash
# 仅输出命令，不执行
pt-archiver --source h=<src>,D=<schema>,t=<table>,u=<user>,p=<pwd> \
  --dest h=<dst>,D=<schema>,t=<table>,u=<user>,p=<pwd> \
  --where "id BETWEEN <start> AND <end>" \
  --limit 1000 --commit-each --bulk-insert --ignore-deletes \
  --progress 10000 --statistics
```

## 方案C：跨实例订正（INSERT...SELECT + 分批游标）
```sql
-- 分批（每批按主键范围），在目标端执行
INSERT INTO <dst_schema>.<table> (col_list)
SELECT col_list FROM <src_schema>.<table> src
WHERE src.id BETWEEN <start> AND <end>
  AND NOT EXISTS (SELECT 1 FROM <dst_schema>.<table> d WHERE d.id = src.id);
-- 循环推进 <start>/<end> 直至覆盖全量
```

## 一致性校验

| 方式 | 命令（输出） | 说明 |
|------|------------|------|
| pt-table-checksum | `pt-table-checksum --databases=<schema> h=<src>` | 主从/跨实例块级校验 |
| 表级 checksum | `CHECKSUM TABLE <schema>.<table>` 双侧对比 | 快速校验 |
| 行数核对 | `SELECT COUNT(*) FROM <schema>.<table>` 双侧 | 粗校验 |

## 回滚与割接

| 阶段 | 动作 | 回滚 |
|------|------|------|
| 迁移前 | 全量备份源端 | 可随时恢复 |
| 迁移中 | 分批执行，记录断点 | 中断后从断点续传 |
| 校验 | 双侧 checksum 一致 | 不一致则重迁差异 |
| 割接 | 停写源→校验→切读流量 | 切回源端（保留源数据不删） |

> 红线：迁移/订正完成并校验一致前，不删除源端数据。

## 异常处理
- 本技能仅生成方案，不直接执行、不暴露原始报错栈。
- 强调执行前必须备份、低峰期、监控复制延迟与负载。
