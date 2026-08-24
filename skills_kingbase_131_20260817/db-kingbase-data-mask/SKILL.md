---
name: "db-kingbase-data-mask"
description: "Kingbase敏感数据识别与脱敏方案技能。识别PII/PCI/PHI类敏感字段，给出动态脱敏（视图重写）与静态脱敏导出建议。适用场景：敏感数据资产梳理；数据脱敏方案设计；GDPR/PIPL去标识化与删除权合规预检。禁用场景：不执行实际脱敏写操作；不执行DELETE删除数据；仅识别与产出方案/脚本建议"
version: "v1.0.0"
tags:
  - "db-security"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "数据库名称（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 敏感数据识别与脱敏方案

## 核心能力

识别PII/PCI/PHI类敏感字段，给出动态脱敏（视图重写+规则函数）建议、静态脱敏导出建议、被遗忘权删除建议。

## 适用场景

- 敏感数据资产梳理
- 数据脱敏方案设计
- GDPR/PIPL去标识化与删除权合规预检

## 禁用场景

- 不执行实际脱敏写操作
- 不执行DELETE删除数据
- 仅识别与产出方案/脚本建议

## 敏感字段识别查询

```sql
-- 识别可能包含敏感信息的字段
SELECT n.nspname as schema, c.relname as table, a.attname as column,
       t.typname as data_type,
       CASE
         WHEN a.attname ~* '(name|realname|fullname|firstname|lastname)' THEN 'PII-姓名'
         WHEN a.attname ~* '(idcard|idnum|sfz|shenfenzheng)' THEN 'PII-身份证'
         WHEN a.attname ~* '(phone|mobile|tel)' THEN 'PII-手机号'
         WHEN a.attname ~* '(email|mail)' THEN 'PII-邮箱'
         WHEN a.attname ~* '(addr|address|home_addr)' THEN 'PII-地址'
         WHEN a.attname ~* '(bank|cardnum|account)' THEN 'PCI-银行卡'
         WHEN a.attname ~* '(password|passwd|pwd|secret)' THEN '敏感-密码'
         WHEN a.attname ~* '(salary|wage|income)' THEN '敏感-收入'
         WHEN a.attname ~* '(health|medical|diagnosis)' THEN 'PHI-健康'
         ELSE '待确认'
       END as sensitive_type
FROM sys_attribute a
JOIN sys_class c ON a.attrelid = c.oid
JOIN sys_namespace n ON c.relnamespace = n.oid
JOIN sys_type t ON a.atttypid = t.oid
WHERE n.nspname NOT IN ('pg_catalog', 'information_schema', 'sys_catalog')
  AND c.relkind = 'r'
  AND (a.attname ~* '(name|phone|mobile|email|idcard|idnum|sfz|addr|bank|card|password|salary|health|medical)'
       OR a.attname ~* '(realname|fullname|firstname|lastname|tel|mail|home_addr|passwd|pwd|secret|wage|income|diagnosis)')
ORDER BY sensitive_type, schema, table;
```

## 动态脱敏方案

```sql
-- 方案1: 视图重写脱敏
-- CREATE VIEW v_user_masked AS
-- SELECT id,
--        overlay(name placing '*' from 2 for length(name)-2) as name,
--        regexp_replace(phone, '(\d{3})\d{4}(\d{4})', '\1****\2') as phone,
--        regexp_replace(email, '(.{2}).*(@.*)', '\1***\2') as email,
--        regexp_replace(idcard, '(\d{4})\d{10}(\d{4})', '\1**********\2') as idcard
-- FROM users;

-- 方案2: 安全函数脱敏
-- CREATE OR REPLACE FUNCTION mask_phone(p_phone text)
-- RETURNS text AS $$
-- BEGIN
--   RETURN regexp_replace(p_phone, '(\d{3})\d{4}(\d{4})', '\1****\2');
-- END;
-- $$ LANGUAGE plpgsql SECURITY DEFINER;
```

## 静态脱敏导出方案

```bash
# 使用sys_dump导出后脱敏
# sys_dump -U sysdba -h localhost -t users --data-only -F c -f /tmp/users.dump mydb
# 编写脱敏脚本处理后导入测试环境
```

## 脱敏规则矩阵

| 数据类型 | 脱敏方式 | 示例 |
|---------|---------|------|
| 姓名 | 保留首字+星号 | 张** |
| 手机号 | 前3后4 | 138****5678 |
| 邮箱 | 前2+星号+域名 | zh***@example.com |
| 身份证 | 前4后4 | 1101**********5678 |
| 银行卡 | 前4后4 | 6222****1234 |
| 地址 | 保留省市 | 北京市朝阳区*** |
| 密码 | 全脱敏 | ****** |
