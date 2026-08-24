---
name: "db-kingbase-restore-test-check"
description: "Kingbase备份恢复可行性检查技能。核心能力：备份文件完整性校验、WAL连续性检查、PITR时间点恢复可行性评估、备份集元数据核对。适用场景：备份可恢复性验证、恢复方案评估、灾备演练前检查、WAL链完整性确认。禁用场景：不执行实际恢复操作、不修改备份文件、不删除备份数据。"
version: "v1.0.0"
tags:
  - "db-query"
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
  - name: "backup_path"
    type: "string"
    required: false
    default: ""
    desc: "备份文件路径（可选）"
  - name: "target_time"
    type: "string"
    required: false
    default: ""
    desc: "目标恢复时间（可选，用于PITR评估，格式：YYYY-MM-DD HH:MM:SS）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 备份恢复可行性检查技能

> 负责Kingbase备份恢复的全链路预检：备份完整性、WAL连续性、PITR可行性、恢复方案评估。

---

## 一、推理框架：恢复可行性诊断链

```
需要验证备份可恢复性
        |
    检查备份文件
    /           \
  完整          损坏
  |             |
检查WAL        标记不可恢复
    |             |
检查连续性    建议重新备份
    |
评估PITR
    |
输出恢复方案
```

### 1.1 恢复可行性检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 备份文件存在 | OS文件检查 | 文件存在且大小>0 |
| 备份文件完整 | 文件头校验 | 包含有效元数据 |
| WAL存在 | `sys_stat_archiver` | 有WAL归档且未清理 |
| WAL连续 | LSN对比 | 备份点与WAL衔接 |
| 归档模式 | `SHOW archive_mode;` | on |

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `sys_is_in_recovery()` | 主库可正常查询 |
| 归档状态 | `sys_stat_archiver` | 无失败记录 |
| WAL保留 | `SHOW archive_command;` | 归档命令有效 |

### 2.2 WAL归档连续性评估

```sql
-- 检查WAL归档状态
SELECT archived_count, failed_count, last_archived_wal, last_archived_time,
       last_failed_wal, last_failed_time
FROM sys_stat_archiver;

-- 评估归档失败是否影响恢复链路
-- 如failed_count > 0，需人工检查归档目录并修复缺失的WAL段
-- 建议：定期监控sys_stat_archiver，确保failed_count为0
```

### 2.3 备份保留策略评估建议

```sql
-- 查看当前数据库时间线（用于PITR评估）
SELECT sys_current_wal_lsn(), now();

-- 查看WAL生成速率（估算备份窗口）
SELECT sys_current_wal_lsn();
-- 间隔一段时间后再次查询，计算差值

-- 建议评估备份保留周期是否覆盖业务RPO要求
-- 如需调整，需修改操作系统层面的备份清理脚本
```

### 2.4 变更后验证
```sql
-- 验证WAL归档连续性
SELECT archived_count, failed_count, last_archived_wal
FROM sys_stat_archiver;

-- 验证当前LSN位置
SELECT sys_current_wal_lsn();

-- 验证数据库状态
SELECT sys_is_in_recovery();
```

---

## 三、备份文件完整性校验

```bash
# 检查备份文件基本信息
ls -lh /backup/path/
file /backup/path/base.tar

# 检查sys_basebackup备份元数据
ls -lh /backup/path/backup_label
 cat /backup/path/backup_label

# 检查备份文件头（应包含Kingbase版本和备份时间）
head -n 20 /backup/path/backup_label

# 检查sys_basebackup生成的tablespace_map
ls -lh /backup/path/tablespace_map
```

---

## 四、WAL连续性检查

```sql
-- 查看当前WAL归档状态
SELECT archived_count, failed_count, last_archived_wal, last_archived_time,
       last_failed_wal, last_failed_time, stats_reset
FROM sys_stat_archiver;

-- 查看当前WAL写入位置
SELECT sys_current_wal_lsn();

-- 查看当前时间线（使用 sys_controldata 工具，在 OS 层执行，非 SQL 函数）
-- sys_controldata -D $KINGBASE_DATA | grep -E 'TimeLineID|Latest checkpoint location'

-- 查看是否有WAL接收端（流复制环境）
SELECT client_addr, state, sent_lsn, write_lsn, flush_lsn, replay_lsn
FROM sys_stat_replication;

-- 备库WAL接收状态
SELECT conninfo, status, receive_start_lsn, received_lsn, latest_end_lsn
FROM sys_stat_wal_receiver;
```

---

## 五、PITR恢复可行性评估

```sql
-- 检查归档模式（PITR必需）
SHOW archive_mode;
SHOW archive_command;

-- 查看恢复目标配置
SHOW recovery_target;
SHOW recovery_target_time;
SHOW recovery_target_lsn;

-- 在备库检查恢复进度
SELECT sys_is_in_recovery();
SELECT sys_last_wal_receive_lsn(), sys_last_wal_replay_lsn(),
       sys_wal_lsn_diff(sys_last_wal_receive_lsn(), sys_last_wal_replay_lsn()) AS replay_lag;

-- 查看可恢复的时间范围（基于WAL归档）
-- 需检查归档目录中最早的WAL文件时间戳
```

### PITR可行性检查流程

```markdown
## 恢复方案选择推理

| 场景 | 推荐方案 | 前提条件 |
|------|----------|----------|
| 全实例恢复 | sys_basebackup + WAL归档 | 有完整物理备份+连续WAL |
| 单库恢复 | sys_dump逻辑备份 + 部分恢复 | 有逻辑备份+可接受部分数据 |
| PITR恢复 | 全备 + WAL到指定时间点 | 备份时间点 <= 目标恢复时间 <= 当前时间 |
| 表级恢复 | sys_dump单表 + INSERT | 有单表备份或可从从库提取 |

## PITR可行性检查流程

1. 确认备份时间点 T1
2. 确认目标恢复时间点 T2
3. 确认当前时间 T3
4. 检查条件：T1 <= T2 <= T3
5. 检查WAL归档是否覆盖 [T1, T2] 区间
6. 输出：可行/不可行 + 缺失的WAL范围
```

---

## 六、备份集元数据核对

```sql
-- 核对备份标签中的信息
-- backup_label 文件内容示例：
-- START WAL LOCATION: 0/2000028 (file 000000010000000000000020)
-- CHECKPOINT LOCATION: 0/2000060
-- BACKUP METHOD: streamed
-- BACKUP FROM: master
-- START TIME: 2026-07-22 10:00:00 CST
-- LABEL: sys_basebackup base backup

-- 检查当前数据库系统标识符（确保备份与恢复目标一致）
SELECT system_identifier FROM sys_control_system();

-- 查看数据库时间线历史
SELECT * FROM sys_stat_wal;
```

---

## 七、版本兼容性说明（V8R6 vs V9）

Kingbase V8R6 与 V9 版本在备份恢复相关系统视图上存在差异，恢复可行性检查时请注意：

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_wal 视图 | 不存在 | 存在 | V9新增WAL统计视图，可直接查看WAL生成统计 |
| sys_stat_wal_receiver 列 | received_lsn 等基础列 | written_lsn / flushed_lsn 等 | V9扩充了接收端统计列 |
| sys_stat_archiver 视图 | 基础列 | 增强列 | V9归档统计视图列更丰富 |
| sys_stat_statements 列名 | total_time / mean_time | total_exec_time / mean_exec_time | V9重命名了时间相关列 |

**适配策略**：
- WAL连续性检查中，V9可通过 sys_stat_wal 获取更详细的WAL统计
- V8R6 需通过 sys_stat_archiver 和 sys_current_wal_lsn() 间接评估WAL状态
- 备库WAL接收状态查询需注意 sys_stat_wal_receiver 列名差异
- 归档状态查询（sys_stat_archiver）两版本基本兼容
- PITR评估逻辑两版本通用

**版本检测SQL**：
```sql
-- 获取Kingbase版本
SELECT version();

-- 检查sys_stat_wal视图是否存在（V9新增）
SELECT count(*) 
FROM information_schema.views 
WHERE table_name = 'sys_stat_wal';
```

## 八、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-restore-test-check:
- "备份验证" / "恢复检查" / "备份完整性"
- "PITR" / "时间点恢复" / "恢复可行性"
- "WAL检查" / "备份可用性" / "灾备演练"
- "sys_basebackup验证" / "WAL连续性"
```
