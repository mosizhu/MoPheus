---
name: "db-mysql-schema-refactor-design"
description: "MySQL存量表结构重构方案设计技能。核心能力：针对存量表设计重构方案，覆盖字段拆分/合并、类型变更、字段增减、在线DDL工具选型（pt-osc/gh-ost）与执行步骤草案，评估重构对业务与复制的影响。适用场景：大表字段冗余治理、类型不精准导致存储浪费、在线DDL工具选型咨询、重构可行性评估。禁用场景：本技能仅产出重构方案与DDL草案，不连接数据库执行任何ALTER或在线DDL；不执行数据订正、不触发实际表重建；分库分表迁移方案由迁移专项技能负责。"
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
    desc: "待重构的表名（可含 schema）"
  - name: "refactor_goal"
    type: "string"
    required: true
    default: ""
    desc: "重构目标，如字段拆分/合并/类型变更/加列/删列等"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 存量表结构重构方案设计

针对存量表设计重构方案，覆盖字段拆分/合并、类型变更、字段增减、在线 DDL 工具选型（pt-osc / gh-ost）与执行步骤草案，评估对业务与复制的影响。轻量化、通用化、不依赖其他 Skill，仅产出重构方案与 DDL 草案，不执行写操作。

## 核心能力
- 单一职责：存量表 + 重构目标 → 重构方案 + 在线 DDL 选型 + 实施草案。

## 适用场景
- 大表字段冗余治理、类型不精准导致存储浪费；
- 在线 DDL 工具选型咨询（pt-osc vs gh-ost）；
- 重构可行性评估。

## 禁用场景 / 安全边界
- 不连接数据库执行任何 ALTER 或在线 DDL；
- 不执行数据订正、不触发实际表重建；
- 分库分表迁移方案由迁移专项技能负责；
- 仅按需手动触发。

## 执行逻辑（轻量化步骤）

### 1. 现状采集（只读查询）
```sql
SELECT table_rows, data_length, index_length,
       ROUND(data_length/1024/1024,2) AS data_mb
FROM information_schema.tables
WHERE table_schema='<schema>' AND table_name='<table>';

SELECT column_name, column_type, is_nullable, column_key, column_default
FROM information_schema.columns
WHERE table_schema='<schema>' AND table_name='<table>'
ORDER BY ordinal_position;
```

### 2. 重构方案设计
- 按 `refactor_goal` 给出具体变更：字段拆分（垂直拆分大字段）、字段合并（相关属性归并）、类型变更（如 INT→BIGINT、VARCHAR 收敛）、加/删列；
- 输出变更前/后对照与目标收益（空间/性能）。

### 3. 在线 DDL 工具选型
| 维度 | pt-osc | gh-ost |
|------|--------|--------|
| 触发机制 | 触发器 | binlog 解析 |
| 主库压力 | 中（触发器开销） | 低（异步应用） |
| 从库延迟 | 可能放大 | 可控、可限流 |
| 适用 | 通用、生态成熟 | 大表、主库敏感 |

- 给出推荐工具与关键参数（chunk-size、限流、双写校验开关）。

### 4. 实施草案与回滚
- 输出执行步骤（备份 → 影子表 → 校验 → 切换）、变更窗口建议；
- 回滚：保留原表/触发器、异常中断即停、可回退到原结构。

## 输出格式（结构化、可渲染）

```
=== 重构方案：order_db.t_order ===
目标：将 remark VARCHAR(2000) 拆分为独立 t_order_remark 表（垂直拆分）
收益：主表行宽下降 ~35%，热点查询提速
在线DDL：推荐 gh-ost（主库敏感、表约 1.2 亿行）
关键参数：--chunk-size=1000 --max-load=Threads_running=50
=== DDL 草案（建议，不执行） ===
CREATE TABLE t_order_remark (order_id BIGINT PK, remark TEXT) ENGINE=InnoDB;
=== 回滚 === 保留原表，中断 gh-ost 即可回退，不丢数据。
```

## 异常处理
- 连接/权限失败：返回 `{status:error, code:CONN_FAIL/PERM_DENY, message:"..."}`。
- 表不存在：返回 `{status:error, code:TABLE_NOT_FOUND, message:"目标表不存在"}`。
- 重构目标不明确：返回 `{status:error, code:PARAM_MISSING, message:"请说明重构目标"}`。
- 捕获异常仅输出结构化错误提示，禁止泄露原始报错栈。
