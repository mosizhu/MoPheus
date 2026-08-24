---
name: "db-mysql-online-ddl-plan"
description: "MySQL大表在线DDL方案设计技能（只读方案）。核心能力：针对大表DDL生成在线变更方案——pt-online-schema-change / gh-ost 工具方案、影子表方案、限速参数、外键处理、复制延迟控制与回滚策略。适用场景：大表加列/改类型/加索引等需在线变更的方案设计。禁用场景：不直接执行任何DDL或第三方工具（pt-osc/gh-ost）、不修改表数据、不执行DROP TABLE；仅输出方案与命令步骤，由运维在低峰期执行。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "table_name"
    type: "string"
    required: true
    default: ""
    desc: "目标表名（格式：schema.table）"
  - name: "ddl_sql"
    type: "string"
    required: true
    default: ""
    desc: "待执行的DDL语句（如：ALTER TABLE ... ADD COLUMN ...）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 大表在线 DDL 方案设计

> 针对大表 DDL 生成在线变更方案：pt-online-schema-change / gh-ost 工具方案、影子表方案、限速、外键处理、复制延迟控制与回滚策略。本技能为 query 级方案，不直接执行。自包含。

## 核心能力
- 单一职责：大表在线 DDL 方案设计（工具选型 + 限速 + 外键/延迟处理 + 回滚）。

## 适用场景
- 大表加列 / 改列类型 / 加索引等需在线变更的方案设计。

## 禁用场景 / 安全边界
- 不直接执行任何 DDL 或第三方工具（pt-osc / gh-ost）、不修改表数据、不执行 DROP TABLE。
- 仅输出方案与命令步骤，由运维在低峰期、有备份前提下执行；单次生成耗时 ≤3s。

## 前置评估
```sql
-- 表大小评估（决定走 INSTANT / INPLACE / 在线工具）
SELECT table_name,
       ROUND((data_length+index_length)/1024/1024,2) AS size_mb,
       table_rows
FROM information_schema.tables
WHERE table_schema='<schema>' AND table_name='<table>';

-- 是否存在外键
SELECT CONSTRAINT_NAME, TABLE_NAME, REFERENCED_TABLE_NAME
FROM information_schema.key_column_usage
WHERE REFERENCED_TABLE_NAME='<table>' OR TABLE_NAME='<table>';

-- 复制延迟基线
SHOW REPLICA STATUS\G
```

## 方案A：gh-ost（推荐，主库低压力）
```bash
gh-ost \
  --host=<host> --port=<port> --user=<user> --password=<pwd> \
  --database=<schema> --table=<table> \
  --alter="ADD COLUMN new_col VARCHAR(50) DEFAULT NULL" \
  --allow-on-replica --cut-over=atomic \
  --throttle-control-replicas='replica_host:3306' \
  --max-load=Threads_running=50 \
  --chunk-size=1000 \
  --execute
# 回滚: gh-ost 自动维护 _<table>_ghc/_<table>_gho，异常时放弃 cut-over 即可，原表不受影响
```

## 方案B：pt-online-schema-change
```bash
pt-online-schema-change \
  --alter="ADD COLUMN new_col VARCHAR(50) DEFAULT NULL" \
  D=<schema>,t=<table> \
  --host=<host> --port=<port> --user=<user> --password=<pwd> \
  --recursion-method=processlist \
  --max-load=Threads_running=50 --critical-load=Threads_running=100 \
  --chunk-size=1000 --sleep=0.5 \
  --no-drop-old-table --execute
# 回滚: 保留原表副本（_<table>_old），确认无误后人工 DROP
```

## 方案C：影子表（无第三方工具时）
```
1. CREATE TABLE <table>_new LIKE <table>;
2. ALTER TABLE <table>_new <ddl>;
3. 应用双写（或触发器同步增量）后，分批 INSERT ... SELECT 迁移历史数据;
4. RENAME TABLE <table> TO <table>_old, <table>_new TO <table>;
5. 回滚: RENAME 还原
```

## 关键技术点

| 关注点 | 处理建议 |
|--------|----------|
| 限速 | 设置 chunk-size、sleep、max-load/critical-load 控制对线上压力 |
| 外键 | gh-ost 需 `--force-table-names` 或暂禁外键；pt-osc 默认不支持外键，需 `–alter-foreign-keys-method` |
| 复制延迟 | 以从库延迟为节流阈值（--throttle-control-replicas） |
| 唯一键 | 影子表/触发器方案注意并发写入唯一冲突 |
| 回滚 | 保留原表副本，cut-over 前均可在异常时放弃 |

## 异常处理
- 本技能仅生成方案，不发起连接、不暴露原始报错栈。
- 强调执行前必须备份、在低峰期、监控复制延迟与负载。
