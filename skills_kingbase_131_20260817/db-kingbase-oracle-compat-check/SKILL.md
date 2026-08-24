---
name: "db-kingbase-oracle-compat-check"
description: "Oracle 迁移至 KingbaseES 的兼容性评估技能。检查兼容模式(compatible_mode)、Oracle 特有数据类型/对象(同义词、序列、包、PL/SQL 存储过程、物化视图、分区表)、NLS 参数与空值语义差异，输出兼容性风险清单与改造建议。适用场景：去 Oracle 国产化替代前的兼容性评估、PL/SQL 对象盘点、迁移改造量评估。禁用场景：不执行结构迁移与数据搬迁、不修改源库或目标库任何配置、不启停实例、不破坏业务数据"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
  - name: source_type
    type: string
    description: "源库类型，固定 oracle"
    required: false
  - name: source_version
    type: string
    description: "源 Oracle 版本，如 11g/12c/19c"
    required: false
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Oracle → KingbaseES 兼容性评估

## 一、评估流程

1. 确认目标端兼容模式是否为 oracle（决定语法/对象兼容基线）
2. 盘点 Oracle 特有对象（同义词、序列、包、PL/SQL 存储过程/函数、物化视图、分区表）
3. 比对数据类型与函数差异（NUMBER、DATE、NVL、DECODE、ROWNUM、SYSDATE 等）
4. 核查 NLS 与空值语义（ora_input_emptystr_isnull 等兼容参数）
5. 输出兼容性风险清单、改造量（人天）与 Go/No-Go 建议
6. 衔接 KDMS 自动化评估（见 db-kingbase-kdms-compat-check）

## 二、兼容模式与兼容参数检查

```sql
-- 1. 查看兼容模式（返回 oracle / postgresql 等）
SHOW compatible_mode;
-- 2. 查看数据库模式（部分版本提供）
SHOW database_mode;
-- 3. Oracle 空值语义：on 时空串按 NULL 处理（与 Oracle 一致）
SHOW ora_input_emptystr_isnull;
-- 4. NLS 日期格式兼容开关
SHOW ora_style_nls_date_format;
SHOW nls_date_format;
SHOW nls_timestamp_format;
```

> 与 PostgreSQL 差异：PG 无 compatible_mode 概念，'' 永远不等于 NULL；Kingbase 通过 ora_input_emptystr_isnull 切换两种语义，迁移 Oracle 时必须置为 on，否则存量空值语义漂移。

## 三、Oracle 特有对象盘点（在 Oracle 兼容模式下可用 user_* 视图）

```sql
-- PL/SQL 存储过程/函数/包/触发器
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('PROCEDURE','FUNCTION','PACKAGE','PACKAGE BODY','TRIGGER')
ORDER BY object_type, object_name;

-- 同义词
SELECT synonym_name, table_owner, table_name, db_link
FROM user_synonyms
ORDER BY synonym_name;

-- 序列
SELECT sequence_name, min_value, max_value, increment_by, last_number
FROM user_sequences
ORDER BY sequence_name;

-- 物化视图
SELECT mview_name, rewrite_enabled, refresh_mode, refresh_method
FROM user_mviews
ORDER BY mview_name;

-- 分区表（通用方式：relkind='p'）
SELECT n.nspname AS schema, c.relname AS table_name
FROM sys_class c
JOIN sys_namespace n ON c.relnamespace = n.oid
WHERE c.relkind = 'p'
ORDER BY n.nspname, c.relname;

-- 通过系统目录核对 plsql 语言对象（跨模式通用）
SELECT n.nspname, p.proname, l.lanname
FROM sys_proc p
JOIN sys_namespace n ON p.pronamespace = n.oid
JOIN sys_language l ON p.prolang = l.oid
WHERE l.lanname = 'plsql'
ORDER BY n.nspname, p.proname;
```

## 四、数据类型映射（Oracle → KingbaseES）

| Oracle | KingbaseES | 备注 |
|--------|-----------|------|
| NUMBER(p) | NUMERIC(p)/INTEGER | 整数优先用 INT |
| NUMBER(p,s) | NUMERIC(p,s) | 保留精度 |
| VARCHAR2(n) | VARCHAR(n) | 同义 |
| CHAR(n) | CHAR(n) | 同义 |
| DATE | DATE/TIMESTAMP | 注意 DATE 含时间，PG 模式不同 |
| TIMESTAMP | TIMESTAMP | 同义 |
| CLOB | TEXT/CLOB | 大文本 |
| BLOB | BYTEA/BLOB | 二进制 |
| LONG | TEXT | 废弃类型需转换 |
| ROWID | 不支持原生 | 用主键或 UROWID 模拟 |
| NVARCHAR2 | VARCHAR | 统一 UTF8 |

## 五、函数与 SQL 语法差异

| Oracle | KingbaseES 写法 |
|--------|----------------|
| NVL(a,b) | COALESCE(a,b) / ISNULL(a,b) |
| SYSDATE | CURRENT_DATE / now() |
| DECODE(...) | CASE WHEN ... END |
| ROWNUM 伪列分页 | LIMIT / OFFSET 或 row_number() |
| 外连接 a.col(+) = b.col | LEFT JOIN |
| DUAL 表 | 支持（兼容视图），也可省略 FROM |
| ADD_MONTHS | 支持（兼容函数） |
| START WITH ... CONNECT BY | 支持（兼容层次查询语法） |

## 六、NLS 与空值语义风险

- `ora_input_emptystr_isnull=on`：插入 '' 落库为 NULL，`WHERE col=''` 等价于 `WHERE col IS NULL`；该参数仅影响写入转换，不影响存量数据。
- NULL 排序位置：Oracle 升序 NULL 在末，Kingbase 默认在首；分页场景需显式 `NULLS FIRST/LAST`。
- 函数多态 `ora_forbid_func_polymorphism`、语句级回滚 `ora_statement_level_rollback`、整数运算 `ora_numop_style` 等需评估是否开启以贴近 Oracle 行为。

## 七、改造量评估

| 风险等级 | 典型对象 | 处理 |
|---------|---------|------|
| 自动兼容 | 普通表/索引/视图 | KDMS 直接转换 |
| 轻改造 | NUMBER 精度、VARCHAR2 长度 | 结构调整 |
| 中改造 | 存储过程/函数、触发器 | 语法适配 |
| 重改造 | 包、复杂层次查询、DBLink | 人工重写 |

按对象类型统计数量 × 单位改造人天，给出总改造量区间。

## 八、诊断链与 PG 差异小结

- 关键视图前缀为 `sys_`（PG 为 `pg_`）；
- 兼容模式与 `ora_*` 参数是 Kingbase 独有，PG 无对应物；
- 物化视图/包/同义词等 Oracle 对象在 PG 模式不可用，必须先确认 `compatible_mode=oracle`；
- 评估完成后交由 db-kingbase-kdms-compat-check 做自动化报告、db-kingbase-data-migrate-plan 出迁移计划。
