---
name: "db-kingbase-tde-encrypt-check"
description: "Kingbase TDE静态加密与keyring检查及建议（纯只读）。核心能力：检查表空间加密状态、pgcrypto扩展使用情况、透明数据加密配置、密钥管理方案评估、列级加密审计。适用场景：静态数据加密合规核查、等保加密项预检、密钥管理评估。禁用场景：不执行密钥轮换、不修改加密配置，仅产出检查报告与建议。"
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

# Kingbase TDE 静态加密检查

## 1. 技能概述

本技能用于Kingbase数据库透明数据加密（TDE）的配置检查与合规评估，覆盖表空间加密、列级加密、密钥管理全维度。

## 2. 检查维度

### 2.1 TDE配置状态检查
```sql
-- 检查TDE是否启用（Kingbase企业版）
SHOW kingbase_tde.enable;

-- 检查加密插件
SELECT * FROM sys_available_extensions
WHERE name LIKE '%crypto%' OR name LIKE '%encrypt%' OR name LIKE '%tde%';

-- 检查已安装的加密扩展
SELECT extname, extversion FROM sys_extension
WHERE extname IN ('pgcrypto','tde', 'kingbase_tde');
```

### 2.2 表空间加密检查
```sql
-- 检查表空间加密属性
SELECT spcname, spcowner, spclocation,
       pg_tablespace_size(oid) AS size_bytes
FROM sys_tablespace
ORDER BY spcname;

-- 检查数据文件加密状态（需超级用户权限）
SELECT * FROM sys_tde_tablespace_info
ORDER BY spcname;
```

### 2.3 列级加密审计
```sql
-- 检查使用pgcrypto加密的列
SELECT n.nspname AS schema,
       c.relname AS table,
       a.attname AS column,
       format_type(a.atttypid, a.atttypmod) AS data_type,
       pg_get_expr(ad.adbin, ad.adrelid) AS default_expr
FROM pg_attribute a
JOIN pg_class c ON a.attrelid = c.oid
JOIN pg_namespace n ON c.relnamespace = n.oid
LEFT JOIN pg_attrdef ad ON ad.adrelid = c.oid AND ad.adnum = a.attnum
WHERE a.attisdropped = false
  AND c.relkind = 'r'
  AND (pg_get_expr(ad.adbin, ad.adrelid) ILIKE '%pgp_sym_encrypt%'
    OR pg_get_expr(ad.adbin, ad.adrelid) ILIKE '%encrypt%'
    OR pg_get_expr(ad.adbin, ad.adrelid) ILIKE '%pgp_pub_encrypt%')
ORDER BY n.nspname, c.relname, a.attname;
```

### 2.4 密钥管理检查
```sql
-- 检查密钥管理配置
SHOW kingbase_tde.keyring_type;

-- 检查密钥文件位置
SHOW kingbase_tde.keyring_path;

-- 检查主密钥状态
SELECT * FROM sys_tde_master_key_info;

-- 密钥轮换历史
SELECT * FROM sys_tde_key_rotation_history
ORDER BY rotation_time DESC;
```

### 2.5 WAL日志加密检查
```sql
-- 检查WAL加密配置
SHOW kingbase_tde.wal_encrypt;

-- 检查归档日志加密
SHOW kingbase_tde.archive_encrypt;
```

## 3. 合规评估对照

### 等保2.0三级要求

| 要求项 | 检查内容 | 达标标准 |
|--------|----------|----------|
| 数据机密性 | TDE表空间加密 | 生产库启用TDE |
| 传输加密 | SSL配置 | ssl=on且证书有效 |
| 密钥管理 | 独立密钥管理 | 密钥与数据分离存储 |
| 密钥轮换 | 定期轮换 | 每90天轮换主密钥 |
| 审计追踪 | 加密操作审计 | 记录密钥使用与轮换 |

### GDPR/PIPL要求

| 要求项 | 检查内容 | 达标标准 |
|--------|----------|----------|
| 静态数据保护 | 列级/表空间加密 | 敏感列启用加密 |
| 数据删除 | 加密数据安全删除 | 删除密钥即数据不可恢复 |
| 数据可携带 | 加密导出 | 导出数据保持加密 |
| 访问控制 | 密钥访问权限 | 最小权限原则 |

## 4. 风险评估与建议

### 检查结果分级

| 级别 | 描述 | 处置建议 |
|------|------|----------|
| 严重 | TDE未启用且存在敏感数据 | 立即启用TDE表空间加密 |
| 高危 | 密钥存储在数据库本地 | 迁移到外部密钥管理(KMIP) |
| 中危 | 密钥超过90天未轮换 | 执行密钥轮换 |
| 低危 | 列级加密使用弱算法 | 升级到AES-256 |
| 信息 | 已启用加密且配置合规 | 保持现状，定期审计 |
