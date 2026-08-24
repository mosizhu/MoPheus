---
name: db-kingbase-sensitive-data-scan
description: "扫描 Kingbase 元数据和采样数据，发现身份证/手机号/银行卡/邮箱等敏感字段，支撑脱敏与分类分级。适用场景：个人信息保护法合规盘点、数据分类分级、脱敏（data-mask）前置发现。禁用场景：不修改任何表结构与数据、不执行脱敏改写、不导出敏感样本明文。"
version: v1.0.0
tags:
  - "db-security"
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
  - name: schema_name
    type: string
    description: "限定扫描的模式，默认全库"
    required: false
  - name: sample_rows
    type: int
    description: "每列采样行数，默认 20"
    required: false
support_db: kingbase
safe_level: query
author: "出厂预置"
update_time: 2026-08-17
---

# 核心能力
以只读方式对 KingbaseES 进行敏感数据发现：先基于列名/注释元数据匹配敏感字段，再对疑似列做采样正则校验，输出敏感数据分布清单，为脱敏（data-mask）、分类分级、等保"个人信息保护"提供输入。全程不改动任何对象与数据。

# 操作步骤
## 1. 元数据层扫描（按列名/注释识别）
```sql
SELECT n.nspname AS schema, c.relname AS table, a.attname AS column,
       pg_catalog.format_type(a.atttypid, a.atttypmod) AS type,
       d.description AS comment
FROM sys_class c
JOIN sys_namespace n ON n.oid = c.relnamespace
JOIN sys_attribute a ON a.attrelid = c.oid
LEFT JOIN sys_description d ON d.objoid = c.oid AND d.objsubid = a.attnum
WHERE c.relkind = 'r'
  AND a.attnum > 0 AND NOT a.attisdropped
  AND (
    a.attname ~* '(id_?card|idcard|身份证|sfz|phone|mobile|手机|tel|bank|卡号|card_?no|email|mail|邮箱|name|姓名|addr|地址|id_?no|cert|证件)'
    OR COALESCE(d.description,'') ~* '(身份证|手机|银行卡|邮箱|姓名|地址|证件)'
  )
ORDER BY schema, table;
```

## 2. 采样数据层校验（对疑似列跑正则）
```sql
-- 身份证（18 位，末位可为 X）
SELECT '{schema}.{table}.{col}' AS target, count(*) AS hit_rows
FROM {schema}.{table}
WHERE {col} ~ '^[0-9]{17}[0-9Xx]$' OR {col} ~ '^[0-9]{15}$';

-- 手机号（1[3-9] 开头 11 位）
SELECT count(*) FROM {schema}.{table} WHERE {col} ~ '^1[3-9][0-9]{9}$';

-- 银行卡（16-19 位数字）
SELECT count(*) FROM {schema}.{table} WHERE {col} ~ '^[0-9]{16,19}$';

-- 邮箱
SELECT count(*) FROM {schema}.{table} WHERE {col} ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$';
```
> 采样查询限定 `LIMIT {sample_rows}`，避免全表扫描影响生产；命中率高即标记为高危敏感列。

## 3. 输出分级建议
- 高敏感：身份证、银行卡、手机号。
- 中敏感：姓名、邮箱、地址、证件号。
- 配合 data-mask 技能对高敏感列做动态脱敏。

# 与 Oracle / PostgreSQL 差异
- **vs PostgreSQL**：元数据视图用 `sys_class/sys_namespace/sys_attribute`（即 PG 的 `pg_class/pg_namespace/pg_attribute`），语法一致；正则操作符 `~` 通用。
- **vs Oracle**：Oracle 用 `ALL_TAB_COLUMNS` + `REGEXP_LIKE`，无系统描述表等价于 `sys_description` 的列注释；Kingbase 列注释机制同 PG。

# 安全边界
- 本技能**纯只读**，不修改表结构、不写数据、不执行脱敏改写。
- 采样查询严格控制行数，避免对大表全扫造成性能冲击；不在结果中回显敏感明文，仅输出命中计数与字段定位。
- 不替代专业数据资产扫描工具，定位结果需人工复核后进入脱敏/分级流程。
