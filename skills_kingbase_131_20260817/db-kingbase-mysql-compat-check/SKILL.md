---
name: "db-kingbase-mysql-compat-check"
description: "MySQL 迁移至 KingbaseES 的兼容性评估技能。盘点 MySQL 特有对象（AUTO_INCREMENT、存储引擎、字符集、ENUM/SET、触发器、存储过程）与语法差异，给出类型映射与改造建议。适用场景：去 MySQL 国产化替代前的兼容性评估、表结构差异分析、迁移改造量评估。禁用场景：不执行结构迁移与数据搬迁、不修改源库或目标库配置、不启停实例、不破坏业务数据"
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
    description: "源库类型，固定 mysql"
    required: false
  - name: source_version
    type: string
    description: "源 MySQL 版本，如 5.7/8.0"
    required: false
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# MySQL → KingbaseES 兼容性评估

## 一、评估流程

1. 确认目标端兼容模式（Kingbase 主流为 oracle / postgresql；MySQL 源建议保持 postgresql 模式，通过 KDMS/KDTS 类型映射与结构转换完成迁移）
2. 在源 MySQL 盘点对象（表/列/引擎/字符集/触发器/例程）
3. 比对类型映射（AUTO_INCREMENT、TINYINT(1)、ENUM/SET、DATETIME、JSON 等）
4. 核查语法差异（反引号标识符、SQL_MODE、GROUP BY 宽松模式、LIMIT、分页、系统变量）
5. 输出差异清单、改造量与 Go/No-Go 建议

## 二、源库对象盘点（在 MySQL 侧执行）

```sql
-- 表与引擎、字符集
SELECT TABLE_NAME, ENGINE, TABLE_COLLATION, TABLE_ROWS
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY TABLE_NAME;

-- 列与类型
SELECT COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COLUMN_DEFAULT, EXTRA
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY TABLE_NAME, ORDINAL_POSITION;

-- AUTO_INCREMENT 自增列
SELECT TABLE_NAME, COLUMN_NAME, EXTRA
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = DATABASE() AND EXTRA LIKE '%auto_increment%';

-- 触发器
SELECT TRIGGER_NAME, EVENT_MANIPULATION, EVENT_OBJECT_TABLE, ACTION_TIMING
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = DATABASE();

-- 存储过程/函数
SELECT ROUTINE_NAME, ROUTINE_TYPE, DTD_IDENTIFIER
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE();
```

## 三、目标端兼容性基线检查（Kingbase 侧）

```sql
-- 兼容模式（MySQL 源通常保持 postgresql 模式）
SHOW compatible_mode;
-- 编码与排序规则
SHOW server_encoding;
SHOW lc_collate;
-- 校对与字符集（UTF8 对应 MySQL 的 utf8mb4）
SHOW client_encoding;
```

> 与 PostgreSQL 差异：Kingbase 同样以 `sys_` 前缀视图替代 `pg_`，并额外提供 Oracle 兼容模式；对 MySQL 迁移，主要借助类型映射与 KDMS 自动转换，而非切换专属 MySQL 模式。

## 四、数据类型映射（MySQL → KingbaseES）

| MySQL | KingbaseES | 备注 |
|-------|-----------|------|
| INT / INTEGER | INT / INTEGER | 同义 |
| BIGINT | BIGINT | 同义 |
| TINYINT(1) | BOOLEAN | KDMS 自动识别 |
| DECIMAL(p,s) | NUMERIC(p,s) | 同义 |
| VARCHAR(n) | VARCHAR(n) | 同义 |
| TEXT / LONGTEXT | TEXT | 大文本 |
| DATETIME | TIMESTAMP | 注意范围与精度 |
| TIMESTAMP | TIMESTAMP | 语义接近 |
| DATE | DATE | 同义 |
| ENUM | VARCHAR + CHECK | 建议改约束 |
| SET | VARCHAR / 数组 | 评估拆分 |
| JSON | JSON | V8R6+ 支持 |
| BLOB / LONGBLOB | BYTEA | 二进制 |
| AUTO_INCREMENT | IDENTITY / SEQUENCE | 自增主键 |

## 五、语法与行为差异

| MySQL | KingbaseES / PostgreSQL 行为 |
|-------|------------------------------|
| 反引号 `col` 标识符 | 改用双引号或直接去掉 |
| ENGINE=InnoDB | 忽略，Kingbase 无引擎概念 |
| GROUP BY 宽松（非聚合列可查） | 严格，必须聚合或 GROUP BY |
| SQL_MODE 控制行为 | 通过兼容参数对齐 |
| LIMIT m,n 分页 | 支持 LIMIT/OFFSET |
| @@系统变量 | 改用 SHOW / sys_settings |
| IF()/IFNULL() | 支持兼容函数，或 COALESCE |
| utf8mb4 | UTF8（Kingbase 默认 UTF8） |

## 六、改造量与风险

- AUTO_INCREMENT → IDENTITY/SEQUENCE：KDMS 自动转换；
- ENUM/SET → VARCHAR+CHECK：需评估校验逻辑；
- 触发器/存储过程：语法适配（DECLARE、游标、HANDLER）；
- SQL_MODE 相关隐式行为：需显式改写。

## 七、诊断链

- 源端用 MySQL 原生 information_schema 盘点；目标端确认兼容模式与编码；
- 评估结论交由 db-kingbase-kdms-compat-check 生成自动化报告、db-kingbase-data-migrate-plan 出迁移计划。

## 八、与 PG 差异小结

- Kingbase 以 `sys_` 前缀系统视图替代 PostgreSQL 的 `pg_`；
- MySQL 迁移主要依赖类型映射与 KDMS/KDTS，而非专用兼容模式（区别于 Oracle 迁移可启用 oracle 兼容模式）。
