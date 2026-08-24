---


name: "db-dm-ha-topology-select"
description: "达梦高可用拓扑选型决策顾问技能（只读）。核心能力：对比数据守护、DSC集群、读写分离三种高可用方案的RTO/RPO、一致性保证与运维成本，输出选型建议与适用边界。适用场景：规划高可用架构、在数据守护/DSC/读写分离间做技术选型决策。禁用场景：不部署或切换任何HA组件、不执行故障转移与配置变更，仅产出选型决策与对比分析。"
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
# 达梦 高可用拓扑选型决策

对比达梦数据守护、DSC集群、读写分离三种高可用方案，输出选型建议与适用边界。

## 核心能力
- 对比数据守护（主备）、DSC集群（共享存储）、读写分离方案的RTO/RPO
- 一致性保证与同步模式分析（SYNC/ASYNC/TIMELY）
- 运维成本与复杂度对比
- 基于业务SLA需求输出选型决策树
- 拓扑建议与容量规划参考

## 适用场景
- 规划高可用架构选型
- 评估现有HA方案合理性
- 数据守护 vs DSC vs 读写分离方案决策
- 容灾架构选型评审

## 禁用场景
- 不部署或切换任何HA组件
- 不执行故障转移与配置变更
- 不修改集群配置参数
- 仅产出选型决策与对比分析

## 选型决策矩阵

| 维度 | 数据守护 | DSC集群 | 读写分离 |
|------|----------|---------|----------|
| RTO | 30s-5min | <30s | 30s-2min |
| RPO | 0(同步)/少量(异步) | 0 | 0(同步)/少量 |
| 共享存储 | 不需要 | 需要 | 不需要 |
| 运维复杂度 | 中 | 高 | 中 |
| 扩展性 | 主备有限 | 节点有限 | 读扩展好 |
| 适用场景 | 容灾备份 | 高可用集群 | 读多写少 |

## 操作模板

```sql
-- ========== 1. 当前实例信息采集 ==========
-- 检查实例角色与模式
SELECT NAME, INSTANCE_NAME, STATUS$, MODE$, DATABASE_ROLE
  FROM V$INSTANCE;

-- 检查是否已配置数据守护
SELECT * FROM V$DMWATCHER;

-- 检查MAL链路
SELECT * FROM V$DMMAL_INFO;

-- 检查DSC集群状态
SELECT * FROM V$DSC_EP_INFO;

-- ========== 2. 负载与容量评估 ==========
-- 当前会话数与最大连接
SELECT COUNT(*) AS CUR_SESSIONS,
       (SELECT SF_GET_PARA_VALUE(1,'MAX_SESSIONS')) AS MAX_SESSIONS
  FROM V$SESSIONS;

-- 检查读写比（通过逻辑读统计）
SELECT STAT_NAME, STAT_VAL
  FROM V$SYSSTAT
 WHERE STAT_NAME IN ('physical_reads','physical_writes',
                     'logical_reads','logical_writes');

-- ========== 3. RTO/RPO需求评估 ==========
-- 检查当前同步模式
SELECT MODE$, STATUS$, DATABASE_ROLE,
       (SELECT PROTECTION_MODE FROM V$DATABASE) AS PROT_MODE
  FROM V$INSTANCE;

-- 检查归档状态（影响RPO）
SELECT ARCHIVED, COUNT(*) AS ARCH_COUNT
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 1
 GROUP BY ARCHIVED;

-- ========== 4. 决策树参考 ==========
-- 若 RTO < 30s 且有共享存储 → 推荐DSC
-- 若 RTO 30s-5min 且需容灾 → 推荐数据守护
-- 若读多写少且需读扩展 → 推荐读写分离
-- 若需两地三中心 → 推荐数据守护+读写分离组合
```

## 选型结论模板

根据采集到的实例信息，结合以下维度输出选型建议：
1. **业务SLA需求**：RTO/RPO目标
2. **基础设施**：是否具备共享存储
3. **负载特征**：读写比例、并发量
4. **运维能力**：团队技术栈匹配度
5. **成本预算**：硬件与运维成本
