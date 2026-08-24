---
name: "db-mysql-data-archive-design"
description: "MySQL数据归档与冷热分离方案设计技能。核心能力：设计数据归档与冷热分离方案，覆盖归档策略（定时/触发式）、分区交换（EXCHANGE PARTITION）、冷热分层存储、大表瘦身（历史数据清理/碎片整理/页压缩）路线，评估对查询与备份的影响。适用场景：历史订单/日志等大表膨胀、查询变慢、备份窗口过长、需冷热分离。禁用场景：本技能仅产出归档方案与操作步骤草案，不连接数据库执行DELETE/PURGE/分区交换等写操作；不删除任何业务数据；分库分表路由设计不在本技能范围。"
version: "v1.0.0"
tags: db-query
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
    desc: "待归档的表名（可含 schema）"
  - name: "archive_condition"
    type: "string"
    required: true
    default: ""
    desc: "归档条件，如 create_time < '2024-01-01' 或 status=已完结且超1年"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 数据归档与冷热分离方案设计

设计数据归档与冷热分离方案，覆盖归档策略、分区交换、冷热分层、大表瘦身路线，并评估对查询与备份的影响。轻量化、通用化、不依赖其他 Skill，仅产出方案与步骤草案，不执行写操作。

## 核心能力
- 单一职责：大表 + 归档条件 → 归档/冷热分离方案 + 大表瘦身路线。

## 适用场景
- 历史订单/日志等大表膨胀、查询变慢、备份窗口过长；
- 需冷热分离、历史数据下线到廉价存储；
- 大表瘦身（碎片整理、页压缩）规划。

## 禁用场景 / 安全边界
- 不连接数据库执行 DELETE / PURGE / 分区交换等写操作；
- 不删除任何业务数据（归档前必备份校验）；
- 分库分表路由设计不在本技能范围；
- 仅按需手动触发。

## 执行逻辑（轻量化步骤）

### 1. 现状采集（只读查询）
```sql
SELECT table_rows, data_length, index_length,
       ROUND(data_length/1024/1024,2) AS data_mb
FROM information_schema.tables
WHERE table_schema='<schema>' AND table_name='<table>';

-- 命中归档条件的数据量估算
SELECT COUNT(*) AS archive_rows
FROM <schema>.<table>
WHERE <archive_condition>;
```

### 2. 归档策略设计
- **定时归档**：按周期（月/季）自动触发，适合规律冷数据；
- **触发式归档**：满足条件的行进入归档流（如状态完结超 N 天）；
- 给出归档目标存储（同实例归档表 / 历史库 / 对象存储导出）。

### 3. 分区交换方案（如按时间分区）
```sql
-- 草案：将冷分区交换到归档表（仅步骤，不执行）
ALTER TABLE t_log EXCHANGE PARTITION p2023 WITH TABLE t_log_archive_2023;
```
- 评估分区键选择（时间列）、分区粒度、交换前后索引一致性。

### 4. 冷热分层与大表瘦身
- 热数据留 InnoDB 高配，冷数据迁廉价存储/压缩表；
- 瘦身：历史数据清理（先归档后删）、碎片整理（OPTIMIZE/在线重建）、页压缩（ROW_FORMAT=COMPRESSED / 透明页压缩）；
- 评估对查询与备份窗口的影响。

## 输出格式（结构化、可渲染）

```
=== 归档方案：order_db.t_order_log ===
归档条件：create_time < '2024-01-01'（预估 3.2 亿行 / 180 GB）
策略：季度定时归档 → 历史库 t_order_log_archive（压缩表）
分区交换：按月考分区，EXCHANGE PARTITION p2023xx → 归档表
瘦身：归档后 OPTIMIZE 主表，ROW_FORMAT=COMPRESSED
影响：热查询不变，备份窗口预计缩短 60%
=== 步骤草案（建议，不执行） ===
1. 备份待归档分区；2. 交换到归档表；3. 校验行数；4. 从主表清除；5. 重建统计。
```

## 异常处理
- 连接/权限失败：返回 `{status:error, code:CONN_FAIL/PERM_DENY, message:"..."}`。
- 表不存在：返回 `{status:error, code:TABLE_NOT_FOUND, message:"目标表不存在"}`。
- 归档条件非法：返回 `{status:error, code:PARAM_INVALID, message:"归档条件无法解析"}`。
- 捕获异常仅输出结构化错误提示，禁止泄露原始报错栈。
