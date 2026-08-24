---

name: "db-dm-archive-gap-check"
description: "达梦归档连续性/断档缺口检查技能（只读诊断）。核心能力：查询 V$ARCH_FILE / V$ARCH_SEND_INFO / V$ARCH_STATUS 校验本地与远程归档文件的 LSN 连续性，定位主备之间的归档断档缺口（起始 LSN/结束 LSN 不连续区间），结合 V$RAPPLY_LSN_INFO 判断备库应用缺口，参照 replica-repair-plan 思路输出分级补全建议（补传归档/重建备库/扩容归档盘等），但不执行任何修复动作。适用场景：主备复制中断后断档诊断、归档盘满导致链路中断排查、切换前归档连续性确认、容灾演练缺口评估。禁用场景：不执行归档补传/修复、不重建备库、不修改归档配置与路径、不删除归档文件、仅只读诊断与建议输出。"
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
# 达梦 归档断档 / 连续性检查

对达梦数据守护环境的归档连续性做只读诊断，定位主备之间的归档断档缺口，并参照 replica-repair-plan 思路输出分级补全建议。本技能只诊断、只给建议，不执行任何修复。

> 只读技能：均为 SELECT 与动态性能视图查询，不执行补传、不重建备库、不删归档、不修改配置。主库侧查发送进度，备库侧查接收/应用进度，跨库比对以 instance_host 区分角色。

## 核心能力
- 校验本地归档文件 LSN 连续性（V$ARCH_FILE）
- 检查主库到备库的归档发送进度（V$ARCH_SEND_INFO）
- 检查归档状态（V$ARCH_STATUS）
- 结合 V$RAPPLY_LSN_INFO 判断备库应用缺口
- 输出断档缺口区间与分级补全建议（不执行修复）

## 适用场景
- 主备复制中断后的断档诊断
- 归档盘满导致链路中断排查
- 计划内切换前的归档连续性确认
- 容灾演练缺口评估

## 禁用场景
- 不执行归档补传/修复
- 不重建备库、不修改归档配置与路径
- 不删除归档文件
- 仅只读诊断与建议输出

## 1. 检查本地归档连续性（主备均可执行）

```sql
-- 归档文件清单与 LSN 区间（确认 ARCH_LSN ~ CLSN 连续）
SELECT ARCH_LSN,
       CLSN,
       PATH,
       CREATE_TIME,
       CLOSE_TIME
  FROM V$ARCH_FILE
 ORDER BY ARCH_LSN;

-- 连续性判读：后一个文件的 ARCH_LSN 应等于前一个文件的 CLSN + 1
-- 若中间出现 LSN 不连续（缺口），即断档缺口区间
```

## 2. 定位断档缺口（主库执行，推荐）

```sql
-- 借助分析函数标记不连续点
SELECT ARCH_LSN,
       CLSN,
       PATH,
       LAG(CLSN, 1, ARCH_LSN - 1) OVER (ORDER BY ARCH_LSN) AS PREV_CLSN
  FROM V$ARCH_FILE
 ORDER BY ARCH_LSN;

-- 断档判读：当 ARCH_LSN != PREV_CLSN + 1 时，
--   [PREV_CLSN+1, ARCH_LSN-1] 即缺失的归档 LSN 区间（缺口）
```

## 3. 检查主库到备库的归档发送进度（主库执行）

```sql
-- 实时/即时/异步归档的发送状态
SELECT ARCH_NAME,
       ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       SEND_LSN,
       CUR_LSN,
       NEXT_SEQ
  FROM V$ARCH_SEND_INFO
 WHERE ARCH_TYPE IN ('REALTIME', 'TIMELY', 'ASYNC')
 ORDER BY ARCH_NAME;
-- ARCH_STATUS: VALID=正常 / INVALID=无效 / SENDING=发送中
-- SEND_LSN 主库已发至备库的 LSN；CUR_LSN 主库当前 LSN
-- 缺口 = CUR_LSN - SEND_LSN（持续偏大且不收敛 → 断档/卡住）

-- 归档总状态
SELECT ARCH_TYPE,
       ARCH_DEST,
       ARCH_STATUS,
       ARCH_SRC
  FROM V$ARCH_STATUS;
```

## 4. 检查备库应用缺口（备库执行）

```sql
-- 备库侧：主库当前 LSN 与备库已应用 LSN
SELECT GRP_NAME,
       INST_NAME,
       PRIMARY_CUR_LSN,
       STANDBY_APPLY_LSN,
       STANDBY_RECV_LSN
  FROM V$RAPPLY_LSN_INFO;
-- 缺口 = PRIMARY_CUR_LSN - STANDBY_APPLY_LSN

-- 备库归档接收目录中的文件连续性
SELECT ARCH_LSN,
       CLSN,
       PATH
  FROM V$ARCH_FILE
 ORDER BY ARCH_LSN;
```

## 5. 断档缺口报告与分级补全建议（不执行修复）

```
【归档断档诊断】host=<instance_host>
- 主库当前 LSN=<cur_lsn>，已发至备库 LSN=<send_lsn>，发送缺口=<gap>
- 本地归档连续性: [OK / 缺口 <start_lsn>~<end_lsn>]
- 备库应用缺口: <apply_gap>
- 断档根因初判: <归档盘满 / 网络中断 / 备库宕机 / 主库归档清理过快>

【分级补全建议】（仅建议，不执行）
- 轻微缺口(主库归档仍在): 确保归档盘有空间，守护自动续传；或手工将缺失归档拷至备库 incoming 路径后由守护重做
- 归档盘满: 清理过期归档/扩容归档盘，守护会自动续传（参照 db-dm-archive-manage）
- 缺口大/主库归档已清理: 需重建备库（参照 db-dm-replica-repair-plan 备库重建流程）
- 切换前发现缺口: 禁止带缺口切换，先补齐或重建备库再切换
```

## 异常处理
- 本地归档不连续 → 先确认是否归档盘满导致写入中断；清理/扩容后由守护自动续传。
- 主库 SEND_LSN 停滞 → 查网络与 MAL 链路（参见 db-dm-mal-link-check），确认备库存活。
- 备库应用缺口持续扩大 → 评估是否需重建备库（参照 db-dm-replica-repair-plan）。
- 主库归档已被清理且缺口无法补传 → 只能重建备库，切换前务必确认 RPO 可接受。
- 切换前发现缺口 → 严禁带缺口切换，先补齐或重建备库。
