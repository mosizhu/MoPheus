---

name: "db-dm-flashback-query"
description: "达梦闪回查询技能（只读）。核心能力：SELECT ... AS OF TIMESTAMP / AS OF SCN 闪回查询历史数据、误删/误改前数据探查、闪回版本查询(VERSIONS BETWEEN)、UNDO保留窗口与ENABLE_FLASHBACK校验。适用场景：误删数据定位、误更新前原值探查、数据修复前比对。禁用场景：仅只读查询不修改数据、不执行实际数据恢复的DML(INSERT/UPDATE/DELETE)、不执行FLASHBACK TABLE等结构恢复、受UNDO_RETENTION与闪回窗口限制、不赋予高危权限。"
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
# 达梦 闪回查询（Flashback Query）

对达梦数据库执行只读闪回查询，探查历史时间点的数据状态，用于误删/误改前的数据定位与修复前比对。本技能不修改任何数据。

## 核心能力
- SELECT ... AS OF TIMESTAMP 基于时间戳闪回查询
- SELECT ... AS OF SCN 基于 SCN 闪回查询
- VERSIONS BETWEEN 闪回版本查询（查看行变更历史）
- UNDO 保留窗口与 ENABLE_FLASHBACK 开关校验
- 误删/误改前数据的只读探查与修复前比对

## 适用场景
- 误 DELETE 后定位被删行
- 误 UPDATE 前原值探查
- 数据修复前的历史值比对
- 审计某行在特定时间点的状态

## 禁用场景
- 仅只读查询，不修改数据
- 不执行实际数据恢复 DML（INSERT/UPDATE/DELETE）
- 不执行 FLASHBACK TABLE 等结构级恢复
- 受 UNDO_RETENTION 与闪回窗口限制（超出窗口无法闪回）
- 不赋予 SYSDBA 等高危权限
- 自包含、单一职责

## 校验闪回能力（只读）

```sql
-- 校验闪回开关是否开启
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ENABLE_FLASHBACK','UNDO_RETENTION');
-- ENABLE_FLASHBACK = 1 才支持闪回查询；UNDO_RETENTION 决定可闪回的时间窗口(秒)

-- 查看当前 SCN（用于 AS OF SCN 基准）
SELECT CURRENT_SCN FROM V$DATABASE;

-- 查看当前时间
SELECT SYSDATE FROM DUAL;
```

## 闪回查询（基于时间戳）

```sql
-- 查询误删/误改前某时刻的数据（只读）
SELECT *
  FROM sales_huge AS OF TIMESTAMP
       TO_DATE('2026-08-01 10:00:00','YYYY-MM-DD HH24:MI:SS')
 WHERE id = 1001;

-- 比对「历史值」与「当前值」差异
SELECT 'HISTORY' AS src, id, amount
  FROM sales_huge AS OF TIMESTAMP
       TO_DATE('2026-08-01 10:00:00','YYYY-MM-DD HH24:MI:SS')
 WHERE id = 1001
 UNION ALL
SELECT 'CURRENT' AS src, id, amount
  FROM sales_huge
 WHERE id = 1001;
```

## 闪回查询（基于 SCN）

```sql
-- 基于 SCN 精确闪回（只读）
SELECT *
  FROM sales_huge AS OF SCN 123456
 WHERE id = 1001;
```

## 闪回版本查询

```sql
-- 查看某行在时间段内的所有变更版本（含 XID、起止时间）
SELECT VERSIONS_STARTSCN,
       VERSIONS_STARTTIME,
       VERSIONS_ENDSCN,
       VERSIONS_ENDTIME,
       VERSIONS_XID,
       id,
       amount
  FROM sales_huge
 VERSIONS BETWEEN TIMESTAMP
       TO_DATE('2026-08-01 09:00:00','YYYY-MM-DD HH24:MI:SS')
   AND TO_DATE('2026-08-01 12:00:00','YYYY-MM-DD HH24:MI:SS')
 WHERE id = 1001;
```

## 误删数据定位（只读探查）

```sql
-- 探查某历史时间点是否存在已被删除的行（用于后续人工修复比对）
SELECT COUNT(*) AS deleted_rows_at_time
  FROM orders AS OF TIMESTAMP
       TO_DATE('2026-08-01 10:00:00','YYYY-MM-DD HH24:MI:SS')
 WHERE order_status = 'PAID'
   AND order_id NOT IN (SELECT order_id FROM orders WHERE order_status = 'PAID');
-- 结果为 0 表示当前仍存在；>0 表示部分行已被删除，需据此生成修复清单
```

> 说明：以上均为只读查询，确认需要恢复时，应将结果导出后由数据修复流程（或 db-dm-data-simple-modify 等）执行受控 DML，本技能不负责落地写入。

## 查询检查清单
1. 确认 ENABLE_FLASHBACK = 1 已开启
2. 确认目标时间点/SNN 在 UNDO_RETENTION 窗口内
3. 确认查询为只读，不含任何 DML
4. 确认结果用于比对/导出，而非直接回写
5. 确认不触及结构级恢复（FLASHBACK TABLE）

## 安全边界
只读安全（query）：仅查询历史数据，不修改任何数据与结构，无业务影响；不执行数据恢复写入。

## 异常处理
- ORA/DM 错误「闪回未开启」：ENABLE_FLASHBACK=0，需由管理员在 dm.ini 开启并重启（本技能不执行）
- 「快照太旧」/超出 UNDO_RETENTION：目标时间点超出闪回窗口，无法闪回，改用备份/归档时间点恢复
- 时间戳格式错误：严格使用 TO_DATE 明确格式串
- SCN 不存在：确认 CURRENT_SCN 基准与可见性
- 任何异常均不触发写入，保持只读

## 输出模板

```json
{
  "skill": "db-dm-flashback-query",
  "instance": "<instance_host>:<instance_port>",
  "query_mode": "AS OF TIMESTAMP",
  "status": "ok",
  "result": {
    "target_time": "2026-08-01 10:00:00",
    "rows_found": 1,
    "note": "只读探查，未修改数据；如需恢复请走受控数据修复流程"
  }
}
```
