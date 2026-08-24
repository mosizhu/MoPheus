---


name: "db-dm-upgrade-check"
description: "达梦版本升级前置检查与兼容性评估技能（只读）。核心能力：版本兼容性检查、数据字典完整性检查、无效对象检查、存储过程/触发器兼容性检查、回退方案生成。适用场景：达梦版本升级前评估、补丁升级检查、跨大版本升级前置评估。禁用场景：不执行实际升级操作、不修改数据、不修改配置。"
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
# 达梦 升级前置检查

对达梦数据库版本升级进行前置兼容性检查与评估，输出检查清单与回退方案。

## 核心能力
- 当前版本信息采集（版本号、编译选项、补丁级别）
- 数据字典完整性检查
- 无效对象检查（存储过程、触发器、视图、函数）
- 存储过程/触发器兼容性检查
- 参数变更影响分析
- 回退方案生成

## 适用场景
- 达梦大版本升级前评估
- 补丁升级前置检查
- 跨版本升级兼容性评估
- 升级回退方案准备

## 禁用场景
- 不执行实际升级操作
- 不修改数据与配置
- 不执行版本升级
- 仅只读检查与评估

## 操作模板

```sql
-- ========== 1. 当前版本信息 ==========
-- 版本与编译信息
SELECT * FROM V$VERSION;
SELECT ID_CODE, SVR_VERSION FROM V$INSTANCE;

-- 字符集
SELECT SF_GET_PARA_VALUE(1,'CHARSET') AS CHARSET,
       SF_GET_PARA_VALUE(1,'UNICODE_FLAG') AS UNICODE_FLAG;

-- ========== 2. 数据字典完整性 ==========
-- 数据字典对象检查
SELECT COUNT(*) AS DICT_COUNT
  FROM DBA_OBJECTS
 WHERE OWNER = 'SYS' AND OBJECT_TYPE = 'TABLE';

-- 无效数据字典对象
SELECT OWNER, OBJECT_NAME, OBJECT_TYPE, STATUS
  FROM DBA_OBJECTS
 WHERE OWNER IN ('SYS','SYSTEM','SYSDBA')
   AND STATUS = 'INVALID';

-- ========== 3. 无效对象检查 ==========
-- 所有无效对象
SELECT OWNER, OBJECT_NAME, OBJECT_TYPE, STATUS
  FROM DBA_OBJECTS
 WHERE STATUS = 'INVALID'
 ORDER BY OWNER, OBJECT_TYPE;

-- 按类型统计无效对象
SELECT OBJECT_TYPE, COUNT(*) AS INVALID_COUNT
  FROM DBA_OBJECTS
 WHERE STATUS = 'INVALID'
 GROUP BY OBJECT_TYPE;

-- ========== 4. 存储过程/触发器兼容性 ==========
-- 存储过程列表
SELECT OWNER, OBJECT_NAME, STATUS
  FROM DBA_PROCEDURES
 WHERE STATUS = 'INVALID';

-- 触发器列表
SELECT OWNER, TRIGGER_NAME, STATUS, TRIGGER_TYPE,
       TRIGGERING_EVENT
  FROM DBA_TRIGGERS
 WHERE STATUS = 'DISABLED';

-- 视图依赖检查
SELECT OWNER, VIEW_NAME, TEXT
  FROM DBA_VIEWS
 WHERE STATUS = 'INVALID';

-- ========== 5. 参数变更影响 ==========
-- 关键参数检查
SELECT PARA_NAME, PARA_VALUE,
       CHECK_VALUE, RUNTIME_VALUE
  FROM V$DM_INI
 WHERE PARA_NAME IN ('COMPATIBLE_MODE','DB_VERSION',
                     'MAX_SESSIONS','MEMORY_POOL',
                     'BUFFER_POOL');

-- 兼容模式检查
SELECT SF_GET_PARA_VALUE(1,'COMPATIBLE_MODE') AS COMPAT_MODE;

-- ========== 6. 数据量评估 ==========
-- 各Schema数据量
SELECT OWNER, COUNT(*) AS OBJ_COUNT
  FROM DBA_OBJECTS
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
 GROUP BY OWNER
 ORDER BY OBJ_COUNT DESC;

-- 表数据量TOP
SELECT OWNER, TABLE_NAME, NUM_ROWS, BLOCKS
  FROM DBA_TABLES
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
 ORDER BY NUM_ROWS DESC;

-- ========== 7. 表空间与存储 ==========
-- 表空间使用情况
SELECT TABLESPACE_NAME, TOTAL_SIZE, FREE_SIZE,
       ROUND((1-FREE_SIZE/TOTAL_SIZE)*100,2) AS USED_PCT
  FROM DBA_TABLESPACES;

-- ========== 8. 回退方案准备 ==========
-- 备份检查（升级前必须有全量备份）
SELECT BACKUP_ID, BACKUP_TYPE, STATUS, START_TIME
  FROM V$BACKUPSET
 WHERE BACKUP_TYPE = 'FULL'
 ORDER BY START_TIME DESC;

-- OGUID与数据守护状态（如有）
SELECT * FROM V$DMWATCHER;
```

## 升级评估输出

1. **兼容性检查清单**：版本、参数、对象兼容性
2. **无效对象清单**：需修复的无效对象
3. **参数变更影响**：新版本参数差异
4. **回退方案**：备份恢复回退步骤
5. **升级建议**：是否可升级及前置修复项
