---


name: "db-dm-tde-encrypt-check"
description: "达梦TDE静态加密与密钥检查技能（纯只读）。检查表空间加密状态、密钥管理状态、透明数据加密配置。适用场景：静态数据加密合规核查、等保加密项预检、密钥管理评估。禁用场景：不执行密钥轮换、不修改加密配置，仅检查与建议。"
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
# 达梦 TDE静态加密检查

检查达梦数据库透明数据加密（TDE）状态、表空间加密状态与密钥管理情况，产出合规评估与整改建议。

## 核心能力
- 检查全库加密状态（V$ENCRYPTION_KEYS）
- 检查表空间加密状态
- 检查加密算法与密钥版本
- 产出加密整改建议

## 适用场景
- 静态数据加密合规核查
- 等保/PIPL加密项预检
- 密钥管理评估
- 数据库迁移前加密评估

## 禁用场景
- 不执行密钥轮换操作
- 不修改加密配置
- 不重新初始化密钥库
- 证书/密钥文件操作属OS级高危，仅检查与建议

## 识别/检查规则
1. 加密状态：V$ENCRYPTION_KEYS查询加密密钥信息
2. 表空间加密：DBA_TABLESPACES的ENCRYPTION状态
3. 密钥管理：密钥库路径与状态
4. 加密算法：检查使用的加密算法强度
5. 未加密敏感表：敏感字段所在表未启用加密

## 操作模板

```sql
-- ========== 1. 检查加密密钥信息 ==========
SELECT ID,
       ENCRYPTION_KEY,
       ALGORITHM,
       CREATE_TIME,
       HASH_KEY
  FROM V$ENCRYPTION_KEYS;

-- ========== 2. 检查表空间加密状态 ==========
SELECT TABLESPACE_NAME,
       STATUS,
       ENCRYPTION,
       ENCRYPTED
  FROM DBA_TABLESPACES
 WHERE TABLESPACE_NAME NOT IN ('SYSTEM','ROLL','TEMP');
-- 注：ENCRYPTED字段标识表空间是否已启用加密

-- ========== 3. 检查数据文件加密 ==========
SELECT TABLESPACE_NAME,
       FILE_NAME,
       BYTES/1024/1024 AS SIZE_MB,
       AUTOEXTENSIBLE,
       STATUS
  FROM DBA_DATA_FILES
 WHERE TABLESPACE_NAME NOT IN ('SYSTEM','ROLL','TEMP')
 ORDER BY TABLESPACE_NAME, FILE_NAME;

-- ========== 4. 检查加密参数配置 ==========
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE UPPER(PARA_NAME) LIKE '%ENCRYPT%'
    OR UPPER(PARA_NAME) LIKE '%CRYPTO%'
    OR UPPER(PARA_NAME) LIKE '%KEY%'
 ORDER BY PARA_NAME;

-- ========== 5. 检查敏感表是否未加密 ==========
SELECT OWNER, TABLE_NAME, TABLESPACE_NAME,
       (SELECT ENCRYPTED FROM DBA_TABLESPACES TS
        WHERE TS.TABLESPACE_NAME = T.TABLESPACE_NAME) AS TS_ENCRYPTED
  FROM DBA_TABLES T
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA','CTISYS')
   AND (TABLE_NAME LIKE '%USER%' OR TABLE_NAME LIKE '%CARD%'
     OR TABLE_NAME LIKE '%ACCOUNT%' OR TABLE_NAME LIKE '%PASSWORD%')
 ORDER BY OWNER, TABLE_NAME;
```

## 输出格式
- 加密状态报告：加密密钥ID、算法、创建时间
- 表空间加密清单：TABLESPACE_NAME、ENCRYPTED状态
- 敏感表风险清单：OWNER、TABLE_NAME、TS_ENCRYPTED（YES/NO）
- 整改建议：创建加密表空间语句模板

## 异常处理
- V$ENCRYPTION_KEYS无数据 -> 表明实例未启用TDE，建议启用
- 表空间ENCRYPTED为NO -> 建议对敏感表所在表空间启用加密
- 参数查询无加密配置 -> 检查dm.ini中ENABLE_ENCRYPT参数
