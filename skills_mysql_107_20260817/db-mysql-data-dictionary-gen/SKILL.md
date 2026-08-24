---
name: "db-mysql-data-dictionary-gen"
description: "MySQL数据字典自动生成与评审技能。核心能力：基于information_schema等只读元数据，自动生成或评审指定库/表的数据字典，涵盖字段含义、数据类型、约束、默认值、枚举值、索引与主外键关系，并标注潜在问题。适用场景：接手存量库梳理字段含义、编写数据字典文档、上线前元数据评审、异构同步字段核对。禁用场景：本技能仅读取元数据并产出字典文档，不执行任何写操作、不修改表结构、不导出业务数据行；不涉及分库分表路由设计；不连接数据库执行DDL。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "db_name"
    type: "string"
    required: false
    default: ""
    desc: "目标库名（不填则生成实例全库字典）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 数据字典生成与评审

基于只读元数据自动生成/评审数据字典，覆盖字段含义、类型、约束、默认值、枚举值、索引与主外键关系。轻量化、通用化、不依赖其他 Skill，仅读取元数据并产出文档，不执行写操作。

## 核心能力
- 单一职责：元数据 → 结构化数据字典 + 问题评审清单。

## 适用场景
- 接手存量库梳理字段含义、补全注释；
- 编写/输出标准数据字典文档；
- 上线前元数据评审、异构同步字段核对。

## 禁用场景 / 安全边界
- 仅读取 information_schema 等只读元数据，不导出业务数据行；
- 不执行任何写操作、不修改表结构、不连接数据库执行 DDL；
- 不涉及分库分表路由设计；
- 仅按需手动触发。

## 执行逻辑（轻量化步骤）

### 1. 采集元数据（只读查询）
```sql
-- 表清单
SELECT table_schema, table_name, table_comment, engine, table_rows
FROM information_schema.tables
WHERE table_schema = '<db_name>'
  AND table_type = 'BASE TABLE';

-- 字段明细
SELECT table_name, column_name, ordinal_position, column_type,
       is_nullable, column_key, column_default, extra, column_comment
FROM information_schema.columns
WHERE table_schema = '<db_name>'
ORDER BY table_name, ordinal_position;

-- 约束与索引
SELECT table_name, column_name, constraint_name, referenced_table_name, referenced_column_name
FROM information_schema.key_column_usage
WHERE table_schema = '<db_name>';

SELECT table_name, index_name, column_name, non_unique, seq_in_index
FROM information_schema.statistics
WHERE table_schema = '<db_name>'
ORDER BY table_name, index_name, seq_in_index;
```

### 2. 生成数据字典
- 逐表输出：字段名、类型、可空、键、默认值、注释、枚举候选（依据 column_type 如 ENUM/注释推断）；
- 输出主键、唯一键、外键关系，标注引用链路；
- 输出二级索引清单及联合索引列顺序。

### 3. 评审标注
- 缺失 COMMENT 的字段、无主键表、冗余/重复索引、超宽 VARCHAR、未用 utf8mb4、ENUM 扩展性风险。

## 输出格式（结构化、可渲染）

```
=== 数据字典：<db_name> ===
表 t_order（订单表 | InnoDB | 约 12,000,000 行）
| 字段 | 类型 | 可空 | 键 | 默认 | 注释 | 枚举/说明 |
| order_id | BIGINT | 否 | PK | - | 订单ID | 自增 |
| status | TINYINT | 否 | | 0 | 状态 | 0待支付/1已付/2已取消 |

索引：PRIMARY(order_id)；idx_user(user_id)；uk_order_no(order_no)
外键：无
=== 评审问题 ===
[WARN] t_log.access_time 字段缺失 COMMENT
[WARN] t_tmp 无主键，影响复制与性能
```

## 异常处理
- 连接失败：返回 `{status:error, code:CONN_FAIL, message:"无法连接实例，请检查地址/端口/账号"}`。
- 权限不足：返回 `{status:error, code:PERM_DENY, message:"当前账号缺少 information_schema 查询权限"}`。
- 库名不存在：返回 `{status:error, code:DB_NOT_FOUND, message:"目标库不存在"}`。
- 捕获异常仅输出结构化错误提示，禁止泄露原始报错栈。
