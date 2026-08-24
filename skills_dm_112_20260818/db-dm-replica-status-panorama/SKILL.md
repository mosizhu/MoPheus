---


name: "db-dm-replica-status-panorama"
description: "达梦复制状态全景查看技能（只读）。核心能力：全景呈现V$RLOG同步状态、V$DMMAL_INFO链路状态、归档状态、主备角色快照，输出主备复制状态全量视图。适用场景：复制健康度巡检、故障排查前置、切换前状态确认。禁用场景：不修改复制配置、不执行切换、不调整参数。"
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
# 达梦 复制状态全景

全景呈现达梦数据守护主备复制状态，覆盖RLOG同步、MAL链路、归档状态与主备角色。

## 核心能力
- V$RLOG同步状态全景（LSN差距、同步模式、刷盘进度）
- V$DMMAL_INFO链路状态查看（MAL链路、源/目的站点、连接状态）
- 归档状态全量查看（归档进度、Gap检测、归档空间）
- 主备角色快照（角色、模式、保护级别、Open模式）
- 守护进程状态快照

## 适用场景
- 复制健康度巡检
- 故障排查前置信息收集
- 扩容/切换前状态确认
- 主备同步进度监控

## 禁用场景
- 不修改复制配置
- 不执行主从切换
- 不调整同步模式参数
- 仅只读查询与全景展示

## 状态评估阈值

| 指标 | 正常 | 警告 | 严重 |
|------|------|------|------|
| LSN差距 | =0 | 1-100MB | >100MB |
| MAL链路状态 | CONNECTED | - | DISCONNECTED |
| 归档Gap | 无 | 有(可恢复) | 有(不可恢复) |
| 守护进程 | ONLINE | - | OFFLINE |
| 备库应用延迟 | <10s | 10-60s | >60s |

## 操作模板

```sql
-- ========== 1. RLOG同步状态全景 ==========
-- RLOG基本信息
SELECT * FROM V$RLOG;

-- 主备LSN差距
SELECT CUR_LSN, CLSN, PLDN, FLUSH_LSN,
       (CUR_LSN - FLUSH_LSN) AS LSN_GAP
  FROM V$RLOG;

-- ========== 2. MAL链路状态 ==========
-- MAL链路全量状态
SELECT MAL_NAME, SOURCE_SITE, DEST_SITE,
       LINK_STATUS, NET_VALID, SEND_QUEUE_SIZE,
       RECV_QUEUE_SIZE
  FROM V$DMMAL_INFO;

-- ========== 3. 守护进程状态 ==========
-- 守护进程详情
SELECT WATCHER_ID, STATUS, DW_TYPE, DW_MODE,
       INST_OGUID, INST_STATUS, DW_STATUS
  FROM V$DMWATCHER;

-- ========== 4. 主备角色快照 ==========
-- 实例角色与模式
SELECT NAME, INSTANCE_NAME, STATUS$, MODE$,
       DATABASE_ROLE, OPEN_MODE
  FROM V$INSTANCE;

-- 数据库保护级别
SELECT DATABASE_ROLE, PROTECTION_MODE, PROTECTION_LEVEL,
       OPEN_MODE, CHECKPOINT_CHANGE#
  FROM V$DATABASE;

-- ========== 5. 归档状态全景 ==========
-- 归档日志生成速率
SELECT TO_CHAR(COMPLETION_TIME,'YYYY-MM-DD HH24') AS HOUR,
       COUNT(*) AS ARCH_COUNT,
       SUM(BLOCKS*BLOCK_SIZE)/1024/1024 AS SIZE_MB
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 1
 GROUP BY TO_CHAR(COMPLETION_TIME,'YYYY-MM-DD HH24')
 ORDER BY HOUR DESC;

-- 归档状态汇总
SELECT STATUS, COUNT(*) AS CNT,
       MIN(FIRST_TIME) AS EARLIEST,
       MAX(COMPLETION_TIME) AS LATEST
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 7
 GROUP BY STATUS;

-- 归档Gap检测
SELECT DEST_NAME, STATUS, GAP_STATUS, ERROR
  FROM V$ARCHIVE_DEST
 WHERE STATUS <> 'VALID';

-- ========== 6. 备库恢复进度 ==========
-- 备库日志应用进度
SELECT * FROM V$RECOVERY_PROGRESS;

-- ========== 7. 综合状态汇总 ==========
-- 实例+守护+MAL综合视图
SELECT I.NAME, I.INSTANCE_NAME, I.STATUS$, I.MODE$,
       I.DATABASE_ROLE,
       W.STATUS AS WATCHER_STATUS,
       W.DW_MODE,
       (SELECT COUNT(*) FROM V$DMMAL_INFO
        WHERE LINK_STATUS = 'CONNECTED') AS MAL_LINKS_OK,
       (SELECT COUNT(*) FROM V$DMMAL_INFO
        WHERE LINK_STATUS <> 'CONNECTED') AS MAL_LINKS_BAD
  FROM V$INSTANCE I
  LEFT JOIN V$DMWATCHER W ON 1=1;
```

## 全景状态输出

输出主备复制状态全景快照，包含：
1. **RLOG同步概览**：LSN差距与同步模式
2. **MAL链路状态**：所有链路连接状态
3. **守护进程状态**：守护进程在线情况
4. **归档状态汇总**：归档生成速率与Gap
5. **综合健康判定**：基于阈值的状态评估
