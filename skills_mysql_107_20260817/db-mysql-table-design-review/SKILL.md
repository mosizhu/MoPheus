---
name: "db-mysql-table-design-review"
description: "MySQL单表结构设计评审与建议技能。核心能力：评审或设计单表结构，覆盖字段类型选型（INT/BIGINT、VARCHAR/CHAR、DECIMAL精度、DATETIME/TIMESTAMP、JSON）、范式与反范式取舍、主键策略（自增/UUID/雪花）、索引策略（主键/二级/联合索引最左前缀）建议。适用场景：新建表结构评审、存量表性能与存储问题排查、字段类型优化咨询、索引设计建议。禁用场景：本技能仅产出评审结论与优化建议草案，不连接数据库执行ALTER等写操作；不执行在线DDL、不修改任何表结构或数据；分库分表方案不在本技能范围内。"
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
    desc: "待评审的表名（可含 schema，如 order_db.t_order）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 单表结构设计评审

评审或设计单表结构，覆盖字段类型选型、范式与反范式取舍、主键与索引策略建议。轻量化、通用化、不依赖其他 Skill，仅产出评审结论与优化建议草案，不执行写操作。

## 核心能力
- 单一职责：单表结构 → 多维度评审结论 + 优化建议草案。

## 适用场景
- 新建表结构评审、上线前表设计把关；
- 存量表性能/存储问题排查、字段类型优化咨询；
- 索引设计建议。

## 禁用场景 / 安全边界
- 不连接数据库执行 ALTER 等写操作；
- 不执行在线 DDL、不修改任何表结构或数据；
- 分库分表方案不在本技能范围内；
- 仅按需手动触发。

## 执行逻辑（轻量化步骤）

### 1. 采集表结构（只读查询）
```sql
SELECT column_name, column_type, is_nullable, column_key,
       column_default, extra, column_comment
FROM information_schema.columns
WHERE table_schema = '<schema>' AND table_name = '<table>'
ORDER BY ordinal_position;

SELECT index_name, column_name, non_unique, seq_in_index
FROM information_schema.statistics
WHERE table_schema = '<schema>' AND table_name = '<table>'
ORDER BY index_name, seq_in_index;
```

### 2. 多维评审
- **字段类型选型**：整数范围是否溢出（INT→BIGINT）、VARCHAR 长度是否超宽、金额是否用 DECIMAL(p,s) 而非 FLOAT、时间用 DATETIME/TIMESTAMP 的时区取舍、JSON 适用边界；
- **范式与反范式**：以 3NF 为基准，指出冗余并可接受的冗余（含一致性维护说明）；
- **主键策略**：自增 ID / 雪花 ID / 业务主键的取舍与理由；
- **索引策略**：主键、二级索引、联合索引最左前缀、冗余/缺失/低选择性索引；
- **命名与约束**：命名规范、NOT NULL/默认值、COMMENT 完整性、字符集 utf8mb4。

### 3. 输出优化建议草案
- 给出「问题等级（高/中/低）+ 现状 + 建议 + 影响」；
- 必要时附优化后 DDL 草案（仅作为建议，不执行）。

## 输出格式（结构化、可渲染）

```
=== 表结构评审：order_db.t_order ===
[高] status 用 INT 存储枚举，建议 TINYINT UNSIGNED（节省空间）
[中] idx_user_status 含低选择性列 status，建议调整联合索引顺序
[低] created_at 缺失 COMMENT，建议补全
=== 优化后 DDL 草案（建议，不执行） ===
ALTER TABLE t_order MODIFY COLUMN status TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '状态';
=== 评审结论 ===
范式：3NF；主键：自增BIGINT；索引建议：保留idx_user(user_id)，重建idx_user_status。
```

## 异常处理
- 连接/权限失败：返回 `{status:error, code:CONN_FAIL/PERM_DENY, message:"..."}`。
- 表不存在：返回 `{status:error, code:TABLE_NOT_FOUND, message:"目标表不存在"}`。
- 捕获异常仅输出结构化错误提示，禁止泄露原始报错栈。
