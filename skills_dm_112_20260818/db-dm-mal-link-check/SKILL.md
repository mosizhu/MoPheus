---

name: "db-dm-mal-link-check"
description: "达梦数据守护 MAL 链路与同步复制链路健康检查技能（只读）。核心能力：查询 V$DMMAL_INFO 校验 MAL 通信链路，查询 V$RAPPLY_STATUS / V$RAPPLY_LSN_INFO / V$RAPPLY_LOG 分析备库 redo 应用进度与 LSN 差距，查询 V$DM_ARCH_STATUS / V$ARCHIVED_LOG 确认归档同步状态，查询 V$WATCHER / V$DMWATCHER 确认守护进程健康，综合输出链路健康度、同步延迟（LSN Gap）与脑裂风险点。适用场景：Data Watch 主备链路巡检、同步延迟排查、切换前链路一致性确认、守护进程异常初诊、容灾演练前置检查。禁用场景：不执行主备切换、不修改 MAL/归档/守护配置、不重建备库、不停止守护进程或实例；仅只读诊断，不触发任何写操作。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 5236
    desc: "达梦实例端口"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 数据守护 MAL 链路 / 同步复制链路检查

对达梦数据守护（Data Watch）主备环境的 MAL 通信链路与 redo 同步链路做只读健康检查，输出链路健康度、同步延迟与脑裂风险点。

> 只读技能：所有语句均为 SELECT 与动态性能视图查询，不执行任何 DDL/DML、不修改配置、不触发切换。主库/备库需分别连接执行，跨库比对请以 instance_host 区分角色。

## 核心能力
- 校验 MAL 通信链路（V$DMMAL_INFO）
- 分析备库 redo 应用进度与 LSN 差距（V$RAPPLY_STATUS / V$RAPPLY_LSN_INFO / V$RAPPLY_LOG）
- 确认归档同步状态（V$DM_ARCH_STATUS / V$ARCHIVED_LOG）
- 确认守护进程健康（V$WATCHER / V$DMWATCHER）
- 计算同步延迟（LSN Gap）并标注脑裂风险点

## 适用场景
- Data Watch 主备链路日常巡检
- 主备同步延迟排查与根因定位
- 计划内切换前的链路一致性确认
- 守护进程（dmwatcher/dmmonitor）异常初诊
- 容灾演练前置链路检查

## 禁用场景
- 不执行主备切换、不修改 MAL/归档/守护配置
- 不重建备库、不停止守护进程或实例
- 仅只读诊断，不触发任何写操作

## 1. 检查 MAL 通信链路（主备均可执行）

```sql
-- MAL 链路信息：链路状态、对端地址、守护端口
SELECT MAL_NAME,
       MAL_INST_NAME,
       MAL_HOST,
       MAL_PORT,
       MAL_DW_PORT,
       MAL_INST_HOST,
       MAL_INST_PORT
  FROM V$DMMAL_INFO;

-- 链路健康判读：
-- MAL_NAME / MAL_INST_NAME 应与 dmmal.ini 配置一致
-- 若某条链路无返回或字段为空，说明 MAL 未建立，需查 dmmal.ini 与网络
```

## 2. 检查备库 redo 应用状态（备库执行）

```sql
-- 备库应用总体状态
SELECT *
  FROM V$RAPPLY_STATUS;
-- APPLY_STATUS = 'APPLY' 表示正常应用；'NO APPLY' 表示停滞

-- 备库 LSN 信息（含主库当前 LSN 与备库应用 LSN）
SELECT GRP_NAME,
       INST_NAME,
       PRIMARY_CUR_LSN,
       STANDBY_CUR_LSN,
       STANDBY_APPLY_LSN,
       STANDBY_RECV_LSN,
       NEXT_SEQ
  FROM V$RAPPLY_LSN_INFO;

-- 实时应用日志明细
SELECT *
  FROM V$RAPPLY_LOG
 ORDER BY APPLY_TIME DESC
 LIMIT 20;
```

## 3. 计算主备同步延迟（LSN Gap）

```sql
-- 主库执行：主库当前写入 LSN
SELECT 'PRIMARY'  AS ROLE,
       CUR_LSN    AS PRIMARY_CUR_LSN,
       FILE_LSN   AS PRIMARY_FILE_LSN,
       FLUSH_LSN  AS PRIMARY_FLUSH_LSN
  FROM V$RLOG;

-- 备库执行：备库当前/已应用 LSN
SELECT 'STANDBY'  AS ROLE,
       CUR_LSN    AS STANDBY_CUR_LSN,
       FILE_LSN   AS STANDBY_FILE_LSN,
       FLUSH_LSN  AS STANDBY_FLUSH_LSN
  FROM V$RLOG;

-- 延迟判读：LSN_GAP = 主库 CUR_LSN - 备库 FLUSH_LSN
--   实时归档(REALTIME) 正常为 0 或小个位数；
--   异步归档(ASYNC) 允许分钟级 RPO，缺口偏大属预期；
--   缺口持续扩大且不收敛 → 链路/应用异常。
```

## 4. 检查归档同步状态（主库执行）

```sql
-- 实时/即时/异步归档的同步进度
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_SAME_LSN,
       ARCH_FLUSH_LSN
  FROM V$ARCHIVED_LOG
 WHERE ARCH_TYPE IN ('REALTIME', 'TIMELY', 'ASYNC')
 ORDER BY ARCH_NAME;

-- ARCH_STATUS: ACTIVE=正常 / STOPPED=停止 / INVALID=无效
-- ARCH_SAME_LSN  备库已接收 LSN
-- ARCH_FLUSH_LSN 备库已应用 LSN

-- 守护态归档状态（REALTIME 专用）
SELECT ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_TASK,
       ARCH_FLOW_LSN
  FROM V$DM_ARCH_STATUS;
```

## 5. 检查守护进程健康（主备均可执行）

```sql
-- 数据守护监视器/守护状态（基线指定视图）
SELECT *
  FROM V$WATCHER;

-- DM8 标准守护进程状态视图（与 V$WATCHER 信息同源，推荐优先使用）
SELECT DW_NAME,
       DW_STATUS,
       DW_MODE,
       DW_TYPE
  FROM V$DMWATCHER;
-- DW_STATUS = 'OPEN'/'VALID' 表示守护进程正常
-- DW_MODE   = 'AUTO' 自动切换 / 'MANUAL' 手动切换 / 'RECOVER' 故障恢复

-- 实例角色与模式
SELECT NAME,
       STATUS,
       DATABASE_ROLE,
       PRIMARY_FLAG
  FROM V$INSTANCE;
```

## 6. 链路健康输出模板

```
【MAL 链路检查】host=<instance_host>
- MAL 链路数: N，异常链路: M
- 链路明细: <MAL_NAME> -> <MAL_INST_NAME>@<MAL_HOST>:<MAL_PORT> [OK/FAIL]
- 守护状态: <DW_NAME> DW_STATUS=<DW_STATUS> DW_MODE=<DW_MODE>
【同步延迟】
- 主库 CUR_LSN=<p_lsn>，备库 FLUSH_LSN=<s_lsn>
- LSN_GAP=<gap>，归档类型=<ARCH_TYPE>
- 结论: [健康(≈0) / 可接受(异步预期) / 异常(持续扩大)]
【脑裂风险】
- 确认监视器: 已配置/缺失   自动切换: AUTO/MANUAL
- 风险点: <无 / 单确认监视器 / 网络分区未隔离>
【处置建议】
- <正常巡检通过 / 需查 MAL 与网络 / 需查归档状态 / 需人工介入切换>
```

## 异常处理
- MAL 链路缺失 → 核对 dmmal.ini 的 MAL_HOST/MAL_PORT 与防火墙，确认 dmserver 已加载 MAL
- V$RAPPLY_STATUS 显示 NO APPLY → 查 V$RAPPLY_LOG 报错、归档盘是否满、备库是否 SUSPEND
- ARCH_STATUS=STOPPED → 实时归档盘满会挂起主库，优先清理/扩容归档空间
- DW_STATUS 异常 → 查 dmwatcher 进程存活与 dmmonitor 确认监视器配置（自动切换必须配置确认监视器，防脑裂）
- LSN_GAP 持续扩大 → 评估网络带宽、归档重做断点，必要时参照 db-dm-replica-repair-plan 重建备库
