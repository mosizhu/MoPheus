---


name: "db-dm-clone-execute"
description: "达梦实例克隆前置预检与方案技能（只读）。核心能力：执行克隆可行性预检——版本一致性、平台兼容性、磁盘空间余量、归档连续性；dmrman备份恢复克隆方案评估；克隆后验证与复制链路配置参考。适用场景：克隆实例、新增数据守护节点、重建从库前评估、测试环境搭建前检查。禁用场景：不执行实际克隆/恢复操作、不安装软件、不修改配置。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
  - name: "clone_method"
    type: "string"
    required: false
    default: ""
    desc: "克隆方式（dmrman_backup/online_backup），可选"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 实例克隆前置预检与方案

执行达梦数据库克隆/复制实例前的只读预检，评估克隆可行性与前置条件，生成克隆方案与验证步骤。

## 核心能力
- 版本一致性与平台兼容性检查
- 磁盘空间余量检查与容量评估
- 归档连续性验证
- dmrman备份恢复克隆方案评估
- 在线备份克隆方案评估
- 克隆后数据验证与复制链路配置参考

## 适用场景
- 克隆/复制实例前评估
- 新增数据守护节点前预检
- 重建从库前评估
- 测试环境搭建前检查
- 跨平台迁移前评估

## 禁用场景
- 不执行实际克隆/恢复操作
- 不安装软件
- 不修改配置
- 仅产出预检报告与方案

## 推理框架

```text
[用户请求: 达梦克隆]
    |
    +-- 克隆方式选择?
    |     +-- dmrman离线备份恢复 --> 停机备份，恢复到目标
    |     +-- 在线备份恢复 --> 不停机，归档恢复到指定时间点
    |     +-- 数据守护新增节点 --> 通过数据守护同步
    |
    +-- 预检评估?
    |     +-- 版本一致 --> 源/目标版本号必须一致
    |     +-- 平台兼容 --> OS/CPU架构一致（跨平台需特殊处理）
    |     +-- 磁盘空间 --> 目标空间 >= 源库数据量 × 1.5
    |     +-- 归档连续 --> 在线恢复需归档日志无间隙
    |
    +-- 克隆方案?
    |     +-- 全量+归档恢复 --> 备份全量 + 恢复归档到指定SCN
    |     +-- 全量恢复 --> 仅恢复全量备份（时间点固定）
    |     +-- 增量备份恢复 --> 全量+增量+归档
    |
    +-- 验证? --> 行数/校验和/数据一致性
    |
    +-- 输出: 预检报告 + 克隆方案 + 验证步骤
```

## 步骤1：版本与平台检查

```sql
-- ========== 源实例版本信息 ==========
SELECT * FROM V$VERSION;
SELECT NAME AS INSTANCE_NAME, VERSION, STATUS
  FROM V$INSTANCE;

-- 查询详细版本信息
SELECT BANNER FROM V$VERSION WHERE BANNER LIKE '%DM%';

-- ========== 字符集与兼容模式 ==========
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('CHARSET','COMPATIBLE_MODE','LENGTH_IN_CHAR',
                     'CASE_SENSITIVE','EXCEL_PATH','LSNR_PORT');

-- 版本一致性检查规则:
-- 1. 源/目标主版本号必须一致（如DM8.1.xxx → DM8.1.xxx）
-- 2. 小版本号建议一致（不同小版本可能存在数据格式差异）
-- 3. 字符集必须一致（GBK/UTF-8不能混用）
-- 4. COMPATIBLE_MODE必须一致（Oracle兼容模式/非兼容模式）

-- ========== 检查数据库魔术号 ==========
SELECT DB_MAGIC FROM V$DATABASE;
-- 克隆后的目标库需更新DB_MAGIC，避免与源库冲突
```

## 步骤2：磁盘空间与容量评估

```sql
-- ========== 数据文件总大小 ==========
SELECT
    TABLESPACE_NAME,
    SUM(BYTES)/1024/1024/1024 AS SIZE_GB,
    COUNT(*) AS FILE_COUNT,
    MAX(BYTES)/1024/1024/1024 AS MAX_FILE_GB
  FROM DBA_DATA_FILES
 GROUP BY TABLESPACE_NAME
 ORDER BY SIZE_GB DESC;

-- 总数据量
SELECT SUM(BYTES)/1024/1024/1024 AS TOTAL_SIZE_GB
  FROM DBA_DATA_FILES;

-- ========== 日志文件大小 ==========
SELECT
    GROUP_ID,
    SUM(BYTES)/1024/1024 AS REDO_SIZE_MB,
    COUNT(*) AS MEMBER_COUNT
  FROM V$RLOG
 GROUP BY GROUP_ID;

-- ========== 归档日志空间 ==========
SELECT
    MIN(SEQUENCE#) AS MIN_SEQ,
    MAX(SEQUENCE#) AS MAX_SEQ,
    MAX(COMPLETION_TIME) AS LAST_ARCH_TIME,
    COUNT(*) AS ARCH_COUNT,
    SUM(BLOCKS * BLOCK_SIZE)/1024/1024/1024 AS ARCH_SIZE_GB
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 7;  -- 最近7天归档

-- 磁盘空间评估规则:
-- 目标磁盘可用空间 >= (数据文件总量 + 归档日志总量) × 1.5
-- 额外预留: 临时表空间 + 回滚段空间
-- 示例: 数据200GB + 归档50GB = 250GB → 目标需375GB以上
```

## 步骤3：归档连续性检查

```sql
-- ========== 归档连续性验证（在线恢复必需） ==========
-- 检查归档日志是否有间隙
SELECT
    SEQUENCE#,
    FIRST_CHANGE#,
    NEXT_CHANGE#,
    ARCHIVED,
    STATUS,
    COMPLETION_TIME,
    -- 检测间隙: 当前日志的FIRST_CHANGE#不等于前一条的NEXT_CHANGE#
    LAG(NEXT_CHANGE#) OVER (ORDER BY SEQUENCE#) AS PREV_NEXT_CHANGE,
    CASE
        WHEN LAG(NEXT_CHANGE#) OVER (ORDER BY SEQUENCE#) IS NULL THEN 'FIRST'
        WHEN LAG(NEXT_CHANGE#) OVER (ORDER BY SEQUENCE#) = FIRST_CHANGE# THEN 'CONTINUOUS'
        ELSE 'GAP DETECTED' END AS CONTINUITY_CHECK
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 1  -- 最近24小时
 ORDER BY SEQUENCE#;

-- 检查归档状态
SELECT ARCH_MODE,       -- ARCHIVE / NOARCHIVE
       ARCHIVELOG_STATUS
  FROM V$ARCHIVELOG;

-- 归档连续性检查规则:
-- 1. 所有SEQUENCE#必须连续（无缺失）
-- 2. 每条日志的FIRST_CHANGE# = 前一条的NEXT_CHANGE#
-- 3. ARCHIVED = YES, STATUS = 'A' (Available)
-- 4. 如有间隙(GAP)，在线恢复将无法恢复到指定时间点

-- 检查当前在线日志
SELECT
    GROUP_ID,
    SEQUENCE#,
    STATUS,
    FIRST_CHANGE#,
    NEXT_CHANGE#,
    BYTES/1024/1024 AS SIZE_MB
  FROM V$RLOG
 ORDER BY GROUP_ID;
```

## 步骤4：克隆方案设计

### 方案A：dmrman离线备份恢复

```bash
# ============================================================
# 方案A: dmrman离线备份+恢复（停机克隆）
# 适用: 可接受停机窗口的克隆场景
# ============================================================

# 步骤1: 停止源库（或在MOUNT状态下备份）
# dmserver /dm/data/SOURCE_DB/dm.ini mount

# 步骤2: 使用dmrman做全量备份
# dmrman CTLSTMT="BACKUP DATABASE '/dm/data/SOURCE_DB/dm.ini' FULL TO FULL_BAK_001 BACKUPSET '/dm/backup/full_bak_001'"

# 步骤3: 校验备份集
# dmrman CTLSTMT="CHECK BACKUPSET '/dm/backup/full_bak_001'"

# 步骤4: 将备份集传输到目标服务器
# scp -r /dm/backup/full_bak_001 target_server:/dm/backup/

# 步骤5: 在目标服务器上恢复
# dmrman CTLSTMT="RESTORE DATABASE '/dm/data/TARGET_DB/dm.ini' FROM BACKUPSET '/dm/backup/full_bak_001'"
# dmrman CTLSTMT="RECOVER DATABASE '/dm/data/TARGET_DB/dm.ini' FROM BACKUPSET '/dm/backup/full_bak_001'"
# dmrman CTLSTMT="RECOVER DATABASE '/dm/data/TARGET_DB/dm.ini' UPDATE DB_MAGIC"

# 步骤6: 启动目标库
# dmserver /dm/data/TARGET_DB/dm.ini

# 回滚:
# 停止目标库: kill -SIGTERM $(pgrep dmserver)
# 删除目标数据: rm -rf /dm/data/TARGET_DB/
```

### 方案B：在线备份+归档恢复

```sql
-- ============================================================
-- 方案B: 在线备份+归档恢复（不停机克隆）
-- 适用: 不能停机的生产库克隆
-- ============================================================

-- 步骤1: 在线全量备份（源库不停机）
-- SQL> BACKUP DATABASE FULL TO BACKUPSET '/dm/backup/online_full' COMPRESSED;

-- 步骤2: 记录备份时的SCN
-- SQL> SELECT CURRENT_SCN FROM V$DATABASE;
-- 或查询备份集信息:
-- SQL> SELECT * FROM V$BACKUPSET WHERE BACKUP_TYPE = 'FULL';

-- 步骤3: 归档当前日志
-- SQL> ALTER SYSTEM ARCHIVE LOG CURRENT;

-- 步骤4: 在目标服务器上恢复全量+归档
-- dmrman CTLSTMT="RESTORE DATABASE '/dm/data/TARGET_DB/dm.ini' FROM BACKUPSET '/dm/backup/online_full'"
-- dmrman CTLSTMT="RECOVER DATABASE '/dm/data/TARGET_DB/dm.ini' WITH ARCHIVEDIR '/dm/backup/archive' UNTIL TIME '2026-08-15 12:00:00'"
-- dmrman CTLSTMT="RECOVER DATABASE '/dm/data/TARGET_DB/dm.ini' UPDATE DB_MAGIC"

-- 在线备份恢复注意事项:
-- 1. 恢复到指定时间点(PITR)需归档日志连续无间隙
-- 2. 恢复后DB_MAGIC需更新，避免与源库冲突
-- 3. 恢复后需重置归档序列号
-- 4. 如需加入数据守护，需按数据守护流程配置
```

### 方案C：增量备份恢复

```sql
-- ============================================================
-- 方案C: 增量备份恢复（大库克隆优化）
-- 适用: 数据量大、全量备份耗时的场景
-- ============================================================

-- 步骤1: 先做一次全量备份（基准备份）
-- SQL> BACKUP DATABASE FULL TO BACKUPSET '/dm/backup/inc_base' COMPRESSED;

-- 步骤2: 做增量备份（只备份变化的数据）
-- SQL> BACKUP DATABASE INCREMENTAL TO BACKUPSET '/dm/backup/inc_001' COMPRESSED;

-- 步骤3: 恢复时先恢复全量再恢复增量
-- dmrman CTLSTMT="RESTORE DATABASE '/dm/data/TARGET_DB/dm.ini' FROM BACKUPSET '/dm/backup/inc_base'"
-- dmrman CTLSTMT="RECOVER DATABASE '/dm/data/TARGET_DB/dm.ini' FROM BACKUPSET '/dm/backup/inc_001'"
-- dmrman CTLSTMT="RECOVER DATABASE '/dm/data/TARGET_DB/dm.ini' WITH ARCHIVEDIR '/dm/backup/archive'"
-- dmrman CTLSTMT="RECOVER DATABASE '/dm/data/TARGET_DB/dm.ini' UPDATE DB_MAGIC"
```

## 步骤5：克隆后验证

```sql
-- ========== 克隆后数据验证 ==========

-- 1. 实例状态验证
SELECT NAME, STATUS, DATABASE_ROLE, OPEN_MODE
  FROM V$DATABASE;
-- 预期: STATUS=OPEN, DATABASE_ROLE=NORMAL(或PRIMARY), OPEN_MODE=READ WRITE

-- 2. 行数比对（源库 vs 目标库）
SELECT
    TABLESPACE_NAME,
    TABLE_NAME,
    NUM_ROWS
  FROM USER_TABLES
 ORDER BY NUM_ROWS DESC;

-- 3. 校验和比对（关键表）
-- 在源库和目标库分别执行
SELECT
    COUNT(*) AS total_rows,
    SUM(DBMS_UTILITY.GET_HASH_VALUE(
        TO_CHAR(id) || '|' || TO_CHAR(user_id), 0, 999999999
    )) AS checksum
  FROM YOURTABLE;

-- 4. 数据文件一致性验证
SELECT
    TABLESPACE_NAME,
    FILE_NAME,
    BYTES/1024/1024 AS SIZE_MB,
    STATUS,
    ONLINE_STATUS
  FROM DBA_DATA_FILES
 ORDER BY TABLESPACE_NAME;

-- 5. 归档状态验证
SELECT ARCH_MODE, ARCHIVELOG_STATUS
  FROM V$ARCHIVELOG;
-- 克隆后归档模式应保持一致

-- 6. DB_MAGIC验证（确保与源库不同）
SELECT DB_MAGIC FROM V$DATABASE;
-- 克隆后的DB_MAGIC应已更新，不能与源库相同
```

## 步骤6：克隆风险评估

```text
风险评估清单:
  1. 版本不一致风险
     - 影响: 恢复可能失败或数据损坏
     - 缓解: 克隆前确认源/目标版本完全一致
     - 检查: SELECT * FROM V$VERSION

  2. 磁盘空间不足风险
     - 影响: 恢复中途失败，目标库数据不完整
     - 缓解: 确保目标可用空间 >= 源数据量 × 1.5
     - 检查: DBA_DATA_FILES 总大小

  3. 归档间隙风险（在线恢复）
     - 影响: 无法恢复到指定时间点
     - 缓解: 恢复前检查归档连续性
     - 检查: V$ARCHIVED_LOG 间隙检测

  4. DB_MAGIC冲突风险
     - 影响: 数据守护组内DB_MAGIC冲突
     - 缓解: 恢复后执行UPDATE DB_MAGIC
     - 检查: V$DATABASE DB_MAGIC

  5. 字符集不一致风险
     - 影响: 数据乱码或恢复失败
     - 缓解: 确保源/目标字符集一致
     - 检查: V$PARAMETER CHARSET

  6. 网络传输风险
     - 影响: 备份集传输中断
     - 缓解: 使用压缩+校验传输
     - 检查: scp/rsync 传输校验
```

## 回滚方案

```bash
# ============================================================
# 克隆回滚步骤
# ============================================================

# 1. 停止目标库实例
# kill -SIGTERM $(pgrep dmserver)

# 2. 删除目标库数据目录（确认不再需要后）
# rm -rf /dm/data/TARGET_DB/

# 3. 清理备份集（如不再需要）
# rm -rf /dm/backup/full_bak_001

# 4. 恢复目标服务器到克隆前状态（如有快照）
# 如使用虚拟机快照，恢复快照即可

# 5. 如克隆用于数据守护新增节点:
# - 停止目标库
# - 清除MAL配置
# - 从守护组中移除目标实例
# - 在监控器中执行: remove group GRP1
```
