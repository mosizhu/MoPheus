---


name: "db-dm-dr-readiness-check"
description: "达梦容灾(DR)就绪度评估技能（只读）。核心能力：评估数据守护健康度、备份策略可用性、归档模式生效情况、RPO估算、容灾演练准备度与切换预案就绪度，输出就绪度评分与缺口清单。适用场景：容灾建设验收、演练前自查、定期容灾巡检。禁用场景：不执行备份、不执行切换、不修改配置。"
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
# 达梦 容灾就绪度评估

评估数据守护健康度、备份可用性、归档状态与切换就绪度，输出DR就绪度评分。

## 核心能力
- 数据守护集群健康度检查（V$DMWATCHER/V$DMMAL_INFO）
- 备份策略可用性与恢复可行性评估
- 归档模式与归档连续性验证
- RPO估算（同步模式+归档频率）
- 切换预案就绪度评估
- 输出DR就绪度评分（0-100）与缺口清单

## 适用场景
- 容灾建设验收
- 演练前自查
- 定期容灾巡检
- SLA达标验证

## 禁用场景
- 不执行备份操作
- 不执行容灾切换
- 不修改集群配置
- 仅只读评估与报告

## 就绪度评估维度

| 维度 | 权重 | 评分标准 |
|------|------|----------|
| 数据守护健康度 | 25% | 守护进程在线+MAL链路正常=满分 |
| 备份可用性 | 25% | 全量+增量+归档完整=满分 |
| 归档连续性 | 15% | 无Gap且连续=满分 |
| RPO达标 | 15% | RPO<=SLA目标=满分 |
| 切换预案就绪 | 10% | 预案完整+最近演练=满分 |
| 监控告警覆盖 | 10% | 关键指标全覆盖=满分 |

## 操作模板

```sql
-- ========== 1. 数据守护健康度 ==========
-- 守护进程状态
SELECT WATCHER_ID, STATUS, DW_TYPE, DW_MODE,
       INST_OGUID, INST_STATUS
  FROM V$DMWATCHER;

-- MAL链路状态
SELECT MAL_NAME, SOURCE_SITE, DEST_SITE, LINK_STATUS
  FROM V$DMMAL_INFO;

-- 主备实例状态
SELECT NAME, INSTANCE_NAME, STATUS$, MODE$, DATABASE_ROLE
  FROM V$INSTANCE;

-- RLOG同步状态
SELECT * FROM V$RLOG;

-- ========== 2. 备份可用性 ==========
-- 最近备份记录
SELECT BACKUP_ID, BACKUP_TYPE, STATUS, START_TIME, END_TIME
  FROM V$BACKUPSET
 ORDER BY START_TIME DESC;

-- 备份保留策略检查
SELECT SF_GET_PARA_VALUE(1,'BAK_USE_AP') AS BAK_USE_AP;

-- ========== 3. 归档连续性 ==========
-- 归档日志状态
SELECT ARCHIVED, STATUS, COUNT(*) AS CNT,
       MIN(COMPLETION_TIME) AS EARLIEST,
       MAX(COMPLETION_TIME) AS LATEST
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 7
 GROUP BY ARCHIVED, STATUS;

-- 归档Gap检测
SELECT * FROM V$ARCHIVE_DEST WHERE STATUS <> 'VALID';

-- ========== 4. RPO评估 ==========
-- 同步模式检查
SELECT PROTECTION_MODE FROM V$DATABASE;

-- 最近归档延迟
SELECT MAX(COMPLETION_TIME - FIRST_TIME) AS MAX_ARCH_DELAY
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 1;

-- ========== 5. 切换就绪度 ==========
-- 数据库角色
SELECT DATABASE_ROLE, OPEN_MODE, PROTECTION_MODE
  FROM V$DATABASE;

-- 备库应用进度
SELECT * FROM V$RECOVERY_PROGRESS;

-- ========== 6. 监控覆盖检查 ==========
-- 检查关键告警配置
SELECT * FROM V$ALERT_CONDITIONS;
```

## 就绪度评分输出

- **90-100分**：容灾就绪，可随时切换
- **70-89分**：基本就绪，存在少量缺口需修补
- **50-69分**：就绪不足，存在明显风险
- **50分以下**：就绪严重不足，需立即整改
