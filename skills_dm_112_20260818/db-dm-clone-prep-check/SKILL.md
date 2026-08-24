---


name: "db-dm-clone-prep-check"
description: "达梦实例克隆前置预检技能（只读）。核心能力：执行克隆可行性预检——源/目标版本一致性、平台兼容性、磁盘空间余量、数据守护状态、归档连续性。适用场景：克隆实例、新增数据守护节点、重建从库前评估。禁用场景：不执行CLONE/恢复操作、不安装软件、不修改配置。"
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
# 达梦 实例克隆前置预检

执行达梦数据库克隆/复制实例前的只读预检，评估克隆可行性与前置条件。

## 核心能力
- 源实例版本与平台信息采集
- 目标环境兼容性评估
- 磁盘空间余量检查
- 数据守护状态检查
- 归档连续性验证

## 适用场景
- 克隆/复制实例前评估
- 新增数据守护节点前预检
- 重建从库前评估
- 测试环境搭建前检查

## 禁用场景
- 不执行CLONE/恢复操作
- 不安装软件
- 不修改配置
- 仅产出预检报告

## 识别/检查规则
1. 版本一致性：源实例版本号与目标安装包版本一致
2. 平台兼容性：操作系统与CPU架构一致
3. 磁盘空间：目标空间至少为源库数据文件总大小的1.5倍
4. 归档连续性：归档日志无间隙
5. 守护状态：数据守护正常运行

## 操作模板

```sql
-- ========== 1. 源实例版本信息 ==========
SELECT * FROM V$VERSION;
SELECT * FROM V$INSTANCE;
SELECT BANNER FROM V$VERSION WHERE BANNER LIKE '%DM%';

-- ========== 2. 字符集与兼容模式 ==========
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('CHARSET','COMPATIBLE_MODE','LENGTH_IN_CHAR','CASE_SENSITIVE');

-- ========== 3. 数据文件总大小 ==========
SELECT SUM(BYTES)/1024/1024/1024 AS TOTAL_SIZE_GB
  FROM DBA_DATA_FILES;
SELECT TABLESPACE_NAME,
       SUM(BYTES)/1024/1024/1024 AS SIZE_GB,
       COUNT(*) AS FILE_COUNT
  FROM DBA_DATA_FILES
 GROUP BY TABLESPACE_NAME
 ORDER BY SIZE_GB DESC;

-- ========== 4. 归档连续性检查 ==========
SELECT MIN(SEQUENCE#) AS MIN_SEQ,
       MAX(SEQUENCE#) AS MAX_SEQ,
       MAX(COMPLETION_TIME) AS LAST_ARCH_TIME,
       COUNT(*) AS ARCH_COUNT
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 1;

-- 检查归档间隙
SELECT SEQUENCE#, FIRST_CHANGE#, NEXT_CHANGE#, ARCHIVED, STATUS
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 1
 ORDER BY SEQUENCE#;

-- ========== 5. 数据守护状态 ==========
SELECT NAME, SVR_MODE, DB_MODE, STATUS, CTL_STATUS
  FROM V$DMWATCHER;
SELECT NAME, ROLE$, STATUS$, MODE$ FROM V$INSTANCE;
SELECT MAL_NAME, SOURCE, DEST, STATE
  FROM V$DMMAL_INFO;

-- ========== 6. 活跃事务检查 ==========
SELECT SESS_ID, SQL_TEXT, STATE, CREATE_TIME
  FROM V$SESSIONS
 WHERE STATE = 'ACTIVE'
   AND SESS_ID <> (SELECT MAX(SESS_ID) FROM V$SESSIONS WHERE STATE='ACTIVE')
 ORDER BY CREATE_TIME;
```

## 输出格式
- 源实例信息：版本号、字符集、兼容模式
- 空间需求：数据文件总大小、建议目标空间
- 归档检查：连续性、间隙
- 守护状态：主备角色、MAL链路
- 预检结论：PASS/FAIL及阻塞项

## 异常处理
- 版本不一致 -> 建议目标安装相同版本
- 空间不足 -> 扩容或清理无用数据
- 归档有间隙 -> 补齐归档日志后执行克隆
- 守护异常 -> 先修复数据守护再克隆
- 活跃长事务 -> 等待事务结束后执行备份
