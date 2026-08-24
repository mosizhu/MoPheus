---
name: "db-mysql-data-mask"
description: "MySQL敏感数据识别与脱敏方案（纯只读）技能。单一职责：识别PII/PCI/PHI类敏感字段，给出动态脱敏（ProxySQL查询重写）建议、静态脱敏导出建议、被遗忘权删除建议。适用场景：敏感数据资产梳理、数据脱敏方案设计、GDPR/PIPL去标识化与删除权合规预检。禁用场景：不执行实际脱敏写操作、不执行DELETE删除数据、不修改业务表数据（safe_level=query，仅识别与产出方案/脚本建议，不执行写操作）；不处理ProxySQL实例本身配置。"
version: "v1.0.0"
tags: db-security
params:
  - name: instance_host
    type: string
    required: true
    default: ""
    desc: 目标 MySQL 实例地址（host:port）
  - name: instance_port
    type: integer
    required: false
    default: 3306
    desc: MySQL 实例端口
  - name: db_name
    type: string
    required: false
    default: ""
    desc: 目标库名（不填表示全局扫描所有业务库）
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 敏感数据识别与脱敏方案

> 单一职责：识别敏感字段（PII/PCI/PHI），产出动态脱敏、静态脱敏导出、被遗忘权删除的方案与脚本建议。轻量化、自包含、不依赖其他 Skill。

## 核心能力
- 按字段名/类型模式识别 PII/PCI/PHI，输出敏感数据清单与分级；给出动态脱敏（ProxySQL 重写）、静态脱敏导出、被遗忘权删除的方案建议。

## 适用场景
- 敏感数据资产梳理、数据脱敏方案设计、GDPR/PIPL 去标识化与删除权合规预检。

## 禁用场景 / 安全边界
- 不执行实际脱敏写操作、不执行 DELETE 删除数据、不修改业务表数据。
- 仅识别与产出方案/脚本建议，不执行写操作；不处理 ProxySQL 实例配置。
- 不调用其他 Skill；仅按需手动触发。

## 执行逻辑（轻量化只读步骤）
1. 按 db_name（或全局）扫描 information_schema.columns，用名称/类型模式匹配敏感字段。
2. 分级标注（PII/PCI/PHI）并输出敏感数据清单。
3. 分别产出动态脱敏、静态脱敏、被遗忘权删除的方案与示例脚本。

## 敏感字段识别（只读）
```sql
-- 按字段名模式识别候选敏感字段
SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME, DATA_TYPE
FROM information_schema.columns
WHERE TABLE_SCHEMA NOT IN ('information_schema','performance_schema','mysql','sys')
  AND (
    COLUMN_NAME REGEXP 'phone|mobile|tel|id_card|identity|idno|email|mail|bank|card|card_no|addr|address|name|realname|passport|salary|income'
  )
ORDER BY TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME;
```

## 敏感数据分级参考
| 类别 | 典型字段 | 脱敏要求 |
|------|---------|---------|
| PII（个人身份信息） | name, id_card, phone, email, address | 去标识化/掩码 |
| PCI（支付卡） | bank_card, card_no, cvv | 强掩码/Token化 |
| PHI（健康信息） | medical, diagnosis, health | 严格去标识化 |

## 动态脱敏方案（ProxySQL 查询重写建议，不执行）
```sql
-- 示例：对包含 phone 的查询做重写掩码（在 ProxySQL 的 mysql_query_rules 中配置）
-- 思路：匹配 SELECT ... phone ... 的规则，改写为用内置函数掩码
-- SELECT CONCAT(LEFT(phone,3), '****', RIGHT(phone,4)) AS phone FROM ...
-- 注：ProxySQL 原生不支持函数改写，需结合 query rewrite 插件或应用层视图/脱敏函数实现；
-- 也可在 MySQL 侧建立脱敏视图（CREATE VIEW v_user_mask AS SELECT id, CONCAT(LEFT(phone,3),'****',RIGHT(phone,4)) phone FROM user;）并授权视图而非基表。
```

## 静态脱敏方案（导出建议，不执行）
```sql
-- 导出时对敏感字段脱敏（示例逻辑，导出前确认脱敏规则）
-- SELECT id, CONCAT(LEFT(id_card,4), REPEAT('*',10), RIGHT(id_card,4)) AS id_card_mask FROM user INTO OUTFILE '/tmp/user_mask.csv';
-- 建议使用专用脱敏工具/ETL 流程，确保导出文件不落非受控环境。
```

## 被遗忘权删除方案（GDPR/PIPL 删除权，不执行）
```sql
-- 定位并删除指定用户数据（需业务确认与留痕）
-- SELECT * FROM user WHERE id = <user_id>;  -- 先确认
-- DELETE FROM user WHERE id = <user_id>;     -- 执行删除（需最小必要、可审计、符合留存例外）
-- 注意：备份与 Binlog 中可能仍留存，需配合数据生命周期与留存策略处理。
```

## 异常处理
- 查询失败时捕获异常，提示检查实例连接与 information_schema 权限，不向上抛出原始堆栈。

## 输出格式
- 结构化输出：敏感数据清单（库/表/字段/类别/分级）+ 动态脱敏方案 + 静态脱敏导出方案 + 被遗忘权删除方案。
