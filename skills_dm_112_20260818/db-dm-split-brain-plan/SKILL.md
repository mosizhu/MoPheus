---


name: "db-dm-split-brain-plan"
description: "达梦高可用集群脑裂防护方案技能（只读方案）。核心能力：脑裂风险检测、仲裁判定、fencing决策与防护步骤生成，覆盖数据守护主备脑裂场景。适用场景：网络分区后集群状态核验、多主冲突排查、切换后唯一主库确认。禁用场景：不自动执行failover、不修改集群配置、不重启节点。"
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
# 达梦 脑裂防护方案

生成达梦数据守护集群脑裂防护方案，覆盖仲裁判定、fencing决策与防护步骤。

## 核心能力
- 脑裂风险检测（多主检测、守护进程状态分析）
- 仲裁判定方案（OGUID/Quorum机制）
- Fencing决策（隔离故障节点）
- 安全确认唯一主库（LSN比较/角色验证）
- 脑裂恢复方案（数据一致性修复）
- 防护机制配置建议

## 适用场景
- 网络抖动后集群状态核验
- 多主冲突排查
- 切换后唯一主库确认
- 脑裂防护机制规划

## 禁用场景
- 不自动执行failover/promote
- 不修改集群配置
- 不重启节点
- 仅产出防护方案与决策步骤

## 操作模板

```sql
-- ========== 1. 脑裂风险检测 ==========
-- 检查是否有多个PRIMARY实例
SELECT NAME, INSTANCE_NAME, STATUS$, MODE$,
       DATABASE_ROLE
  FROM V$INSTANCE;

-- 守护进程状态（检测是否存在多个主库）
SELECT WATCHER_ID, STATUS, DW_TYPE, DW_MODE,
       INST_OGUID, INST_STATUS, DW_STATUS
  FROM V$DMWATCHER;

-- ========== 2. 仲裁判定 ==========
-- OGUID检查（确认集群唯一标识）
SELECT INST_OGUID FROM V$DMWATCHER;

-- MAL链路状态（检测网络分区）
SELECT MAL_NAME, SOURCE_SITE, DEST_SITE,
       LINK_STATUS, NET_VALID
  FROM V$DMMAL_INFO;

-- LSN比较（确认数据最新节点）
SELECT CUR_LSN, CLSN, PLDN, FLUSH_LSN
  FROM V$RLOG;

-- ========== 3. 唯一主库确认 ==========
-- 数据库角色与模式
SELECT NAME, DATABASE_ROLE, OPEN_MODE,
       PROTECTION_MODE, CHECKPOINT_CHANGE#
  FROM V$DATABASE;

-- 实例状态
SELECT NAME, INSTANCE_NAME, STATUS$, MODE$,
       DATABASE_ROLE, STARTUP_TIME
  FROM V$INSTANCE;

-- ========== 4. Fencing决策 ==========
-- Fencing决策树:
-- 1. 检测到多个PRIMARY → 触发Fencing
-- 2. 比较各候选主库的LSN/SCN
-- 3. 选择LSN最大的节点作为唯一主库
-- 4. 隔离其他PRIMARY节点:
--    a. 停止守护进程: dmwatcher stop
--    b. 关闭数据库: shutdown immediate
--    c. 标记为STANDBY等待恢复

-- ========== 5. 脑裂恢复方案 ==========
-- 步骤1: 确认唯一主库
-- 步骤2: 隔离其他主库（shutdown）
-- 步骤3: 从唯一主库重建备库:
--    a. 全量备份主库
--    b. 恢复到故障节点
--    c. 配置为STANDBY
--    d. 启动守护进程
-- 步骤4: 验证数据一致性

-- ========== 6. 防护机制检查 ==========
-- 守护进程配置
SELECT DW_TYPE, DW_MODE, INST_OGUID
  FROM V$DMWATCHER;

-- 保护模式检查
SELECT PROTECTION_MODE, PROTECTION_LEVEL
  FROM V$DATABASE;

-- ========== 7. 脑裂预防建议 ==========
-- 1. 配置多数派仲裁节点（奇数节点）
-- 2. 设置合理的OGUID
-- 3. 启用守护进程自动Fencing
-- 4. 配置网络冗余（双网bond）
-- 5. 设置心跳超时阈值
SELECT SF_GET_PARA_VALUE(1,'DW_TIMEOUT') AS DW_TIMEOUT,
       SF_GET_PARA_VALUE(1,'DW_POLLING_INTERVAL') AS DW_POLLING;
```

## 脑裂防护输出

1. **脑裂检测结果**：是否存在多主风险
2. **仲裁判定结论**：唯一主库确认
3. **Fencing决策**：需要隔离的节点清单
4. **恢复步骤**：脑裂后的数据一致性修复方案
5. **预防建议**：防护机制配置优化
