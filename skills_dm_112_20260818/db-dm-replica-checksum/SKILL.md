---


name: "db-dm-replica-checksum"
description: "达梦主备一致性校验方案技能（只读）。核心能力：LSN对比、关键表行数比对、表结构一致性校验，输出一致性结论与差异项。适用场景：切换前一致性确认、疑似数据漂移排查、定期一致性巡检。禁用场景：不修复差异、不修改数据、不执行主备切换。"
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
# 达梦 主备一致性校验

对达梦数据守护主备库执行一致性校验，覆盖LSN对比、关键表行数比对、表结构清单比对。

## 核心能力
- 主备LSN对比（V$RLOG）
- 关键业务表行数比对
- 表结构清单比对（DBA_TAB_COLUMNS）
- 输出一致性结论与差异项

## 适用场景
- 计划内切换前一致性确认
- 疑似数据漂移排查
- 定期一致性巡检
- 容灾演练前检查

## 禁用场景
- 不修复差异
- 不修改数据
- 不执行主备切换
- 不重算全量checksum
- 仅只读查询与对比

## 识别/检查规则
1. LSN对比：主库V$RLOG的LSN与备库一致
2. MAL链路状态：V$DMMAL_INFO确认同步链路正常
3. 关键表行数：主备两侧相同表行数一致
4. 表结构一致性：列数、类型、长度一致

## 操作模板

```sql
-- ========== 1. 主库LSN查询 ==========
SELECT NAME,
       CUR_LSN AS CURRENT_LSN,
       FLUSH_LSN,
       CLSN,
       CREATE_TIME
  FROM V$RLOG;

-- ========== 2. 备库LSN查询（在备库执行） ==========
SELECT NAME,
       CUR_LSN AS STANDBY_CUR_LSN,
       APPLY_LSN,
       CLSN
  FROM V$RLOG;

-- ========== 3. MAL链路状态 ==========
SELECT MAL_NAME, SOURCE, DEST, STATE, MODE
  FROM V$DMMAL_INFO;

-- ========== 4. 数据守护状态 ==========
SELECT NAME, ROLE$, STATUS$, MODE$
  FROM V$INSTANCE;
SELECT NAME, SVR_MODE, DB_MODE, STATUS, CTL_STATUS
  FROM V$DMWATCHER;

-- ========== 5. 关键表行数比对 ==========
-- 主库执行
SELECT 'TB_USER' AS TABLE_NAME, COUNT(*) AS MASTER_CNT FROM &schema.TB_USER
UNION ALL
SELECT 'TB_ORDER', COUNT(*) FROM &schema.TB_ORDER
UNION ALL
SELECT 'TB_ACCOUNT', COUNT(*) FROM &schema.TB_ACCOUNT;
-- 备库执行同样查询，对比结果

-- ========== 6. 表结构一致性 ==========
SELECT TABLE_NAME, COLUMN_NAME, DATA_TYPE, DATA_LENGTH, DATA_PRECISION, NULLABLE
  FROM DBA_TAB_COLUMNS
 WHERE OWNER = UPPER('&schema')
   AND TABLE_NAME IN ('TB_USER','TB_ORDER','TB_ACCOUNT')
 ORDER BY TABLE_NAME, COLUMN_NAME;
```

## 输出格式
- LSN对比报告：主库CUR_LSN、备库APPLY_LSN、差异
- MAL链路状态：MAL_NAME、STATE、MODE
- 行数对比：TABLE_NAME、主库CNT、备库CNT、差异
- 结构对比：TABLE_NAME、列数、类型差异
- 一致性结论：PASS/FAIL

## 异常处理
- LSN差异大 -> 检查MAL链路状态与同步延迟
- MAL链路异常 -> 检查网络连接与dmmal.ini配置
- 行数不一致 -> 标记差异表，进一步行级校验
- 结构不一致 -> 标记差异列，检查DDL是否在备库应用
