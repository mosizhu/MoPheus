---


name: "db-dm-data-mask"
description: "达梦敏感数据识别与脱敏方案技能（纯只读）。识别PII/PCI/PHI类敏感字段，给出动态脱敏（视图重写）建议与静态脱敏导出建议。适用场景：敏感数据资产梳理、数据脱敏方案设计、等保合规预检。禁用场景：不执行实际脱敏写操作、不修改业务数据，仅识别与产出方案。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 敏感数据识别与脱敏方案

对达梦数据库执行敏感字段识别，产出动态脱敏（视图重写）与静态脱敏方案，仅只读查询不修改数据。

## 核心能力
- 基于DBA_TAB_COLUMNS扫描PII/PCI/PHI敏感字段
- 基于字段名/数据类型/注释自动分类敏感级别
- 产出动态脱敏视图DDL建议
- 产出静态脱敏导出脚本建议

## 适用场景
- 敏感数据资产梳理
- 数据脱敏方案设计
- 等保/GDPR个人信息保护合规预检
- 测试环境数据脱敏

## 禁用场景
- 不执行实际脱敏写操作
- 不执行DELETE删除业务数据
- 不修改业务表结构
- 仅识别与产出方案建议

## 识别/检查规则
1. PII字段：姓名(ID_CARD/PHONE/EMAIL/NAME/ADDRESS)
2. PCI字段：银行卡号(CARD_NO/BANK_CARD/ACCOUNT)
3. PHI字段：医疗病历(MEDICAL/DIAGNOSIS/HEALTH)
4. 高风险类型：VARCHAR存储身份证/手机号未加密
5. 敏感列权限检查：DBA_TAB_PRIVS中敏感列的GRANT情况

## 操作模板

```sql
-- ========== 1. 扫描敏感字段 ==========
SELECT OWNER, TABLE_NAME, COLUMN_NAME, DATA_TYPE, DATA_LENGTH,
       COMMENTS
  FROM DBA_TAB_COLUMNS C
  LEFT JOIN DBA_COL_COMMENTS CM
    ON C.OWNER = CM.OWNER AND C.TABLE_NAME = CM.TABLE_NAME
    AND C.COLUMN_NAME = CM.COLUMN_NAME
 WHERE C.OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
   AND (UPPER(C.COLUMN_NAME) LIKE '%ID_CARD%'
     OR UPPER(C.COLUMN_NAME) LIKE '%PHONE%'
     OR UPPER(C.COLUMN_NAME) LIKE '%MOBILE%'
     OR UPPER(C.COLUMN_NAME) LIKE '%EMAIL%'
     OR UPPER(C.COLUMN_NAME) LIKE '%CARD_NO%'
     OR UPPER(C.COLUMN_NAME) LIKE '%BANK%'
     OR UPPER(C.COLUMN_NAME) LIKE '%PASSWORD%'
     OR UPPER(C.COLUMN_NAME) LIKE '%ADDRESS%'
     OR UPPER(C.COLUMN_NAME) LIKE '%NAME%')
 ORDER BY OWNER, TABLE_NAME;

-- ========== 2. 检查敏感字段访问权限 ==========
SELECT GRANTEE, OWNER, TABLE_NAME, COLUMN_NAME, PRIVILEGE
  FROM DBA_COL_PRIVS
 WHERE OWNER NOT IN ('SYS','SYSTEM')
 ORDER BY TABLE_NAME, COLUMN_NAME;

-- ========== 3. 动态脱敏视图建议 ==========
-- 对手机号脱敏：保留前3后4
CREATE OR REPLACE VIEW v_user_masked AS
SELECT user_id,
       SUBSTR(phone, 1, 3) || '****' || SUBSTR(phone, -4) AS phone_masked,
       user_name,
       REGEXP_REPLACE(id_card, '(.{4}).+(.{4})', '\1**********\2') AS id_card_masked
  FROM tb_user;

-- ========== 4. 静态脱敏导出建议 ==========
-- 导出时脱敏身份证号
SELECT user_id,
       user_name,
       RPAD(SUBSTR(id_card, 1, 6), LENGTH(id_card), '*') AS id_card_masked,
       SUBSTR(phone, 1, 3) || '****' || SUBSTR(phone, -4) AS phone_masked
  FROM tb_user;
```

## 输出格式
- 敏感字段清单：OWNER、TABLE_NAME、COLUMN_NAME、DATA_TYPE、敏感类型、脱敏建议
- 权限风险清单：GRANTEE、COLUMN_NAME、PRIVILEGE
- 脱敏方案：动态视图DDL + 静态导出SQL模板

## 异常处理
- DBA_COL_COMMENTS无数据 -> 建议补充字段注释后重新扫描
- 视图创建权限不足 -> 由DBA在SYSDBA会话下创建脱敏视图
- 敏感字段命名不规范 -> 补充字段注释辅助识别
