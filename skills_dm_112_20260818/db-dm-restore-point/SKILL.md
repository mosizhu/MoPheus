---

name: "db-dm-restore-point"
description: "达梦闪回恢复点（Restore Point）生命周期管理技能。核心能力：通过 CREATE RESTORE POINT 创建命名闪回恢复点、DROP RESTORE POINT 删除恢复点、查询 V$RESTORE_POINT 列举已有恢复点，并支持基于恢复点 LSN 的 AS OF 闪回查询来定位变更前数据状态；所有变更均为轻量级、可回滚（删除即撤销）的对象级操作。适用场景：大版本/结构变更前的安全锚点、误删数据前的快照标记、逻辑修复前的数据状态留存、回归比对基准点建立。禁用场景：禁止在生产业务高峰（交易日、大促、批量跑批时段）随意创建大量恢复点；禁止对恢复点执行任何表/数据删除或实例级操作；禁止以恢复点替代正式备份；禁止赋予 SUPER/DBA 等超级权限；ENABLE_FLASHBACK=0 未开启闪回时不可创建恢复点。"
version: "v1.0.0"
tags: db-modify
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
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 闪回恢复点（Restore Point）管理

对达梦闪回恢复点做轻量级生命周期管理：创建命名恢复点、列举/查询恢复点、删除恢复点，并支持基于恢复点锚点做 AS OF 闪回查询。恢复点为可回滚的对象级快照锚点，仅标记当前 LSN，不复制数据。

> 本技能为 modify 类，但仅包含 CREATE/DROP RESTORE POINT 与只读查询两类轻量、可回滚的变更。严禁数据删除、表结构销毁、实例下线、超级权限赋予等高危操作。

## 核心能力
- CREATE RESTORE POINT 创建命名恢复点（轻量、可回滚）
- DROP RESTORE POINT 删除恢复点（即回滚撤销）
- 查询 V$RESTORE_POINT 列举已有恢复点
- 基于恢复点 LSN 的 AS OF 闪回查询，定位变更前数据状态

## 适用场景
- 大版本升级 / 结构变更（DDL）前的安全锚点
- 批量逻辑修复 / 数据订正前的快照标记
- 误删数据前的状态留存与快速比对基准
- 回归测试的比对基准点建立

## 禁用场景
- 禁止在生产业务高峰（交易日、大促、批量跑批时段）随意创建大量恢复点
- 禁止对恢复点执行任何表/数据删除或实例级操作
- 禁止以恢复点替代正式备份（恢复点不保证可恢复，受闪回窗口与空间限制）
- 禁止赋予 SUPER/DBA 等超级权限
- ENABLE_FLASHBACK=0（未开启闪回）时不可创建恢复点

## 变更前检查清单（创建恢复点前必做）
1. 确认闪回已开启：`SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME='ENABLE_FLASHBACK';` 须返回 1；为 0 时不可创建（该参数为静态参数，开启需重启实例，须走变更窗口）。
2. 确认实例状态为 OPEN、非 MOUNT/SUSPEND：`SELECT STATUS FROM V$INSTANCE;`
3. 确认现有恢复点数量，避免泛滥：`SELECT COUNT(*) FROM V$RESTORE_POINT;`（建议单实例 ≤ 业务约定上限，如 10 个）。
4. 确认命名规范：字母/数字/下划线，长度 ≤ 128，全局唯一，建议带业务与日期前缀（如 RP_PRE_DDL_20260815）。
5. 确认处于低峰/变更窗口，非生产高峰。
6. 确认用途仅为快照锚点，已另有正式备份兜底。

## 操作模板

```sql
-- ========== 1. 创建恢复点（轻量、可回滚） ==========
CREATE RESTORE POINT RP_PRE_DDL_20260815;

-- ========== 2. 列举/查询已有恢复点 ==========
SELECT *
  FROM V$RESTORE_POINT;
-- 关键列：NAME 恢复点名、LSN 锚点 LSN、TIME 创建时间
-- 定位单点：
SELECT NAME, LSN, TIME
  FROM V$RESTORE_POINT
 WHERE NAME = 'RP_PRE_DDL_20260815';

-- ========== 3. 基于恢复点锚点做闪回查询（只读，不改数据） ==========
-- 先取恢复点 LSN
SELECT LSN FROM V$RESTORE_POINT WHERE NAME = 'RP_PRE_DDL_20260815';
-- 按 LSN 闪回查询变更前数据
SELECT * FROM SCHEMA.TB_ORDER AS OF LSN <lsn>;
-- 或按时间戳闪回（<time> 取恢复点 TIME）
SELECT * FROM SCHEMA.TB_ORDER AS OF TIMESTAMP '<time>';

-- ========== 4. 删除恢复点（回滚/撤销，无数据影响） ==========
DROP RESTORE POINT RP_PRE_DDL_20260815;
```

## 回滚方案
- 恢复点为轻量、可撤销对象，DROP RESTORE POINT <name> 即完全回滚，不影响任何业务数据。
- 若命名错误 / 变更取消 / 不再需要：直接执行 DROP RESTORE POINT <name>;
- 回滚验证：`SELECT * FROM V$RESTORE_POINT WHERE NAME='<name>';` 应返回空结果集。
- 多恢复点清理：逐一 DROP，或确认全部无用后逐个删除（不支持批量 DROP ALL）。

## 安全边界
- 仅允许 CREATE/DROP RESTORE POINT 与只读查询（含 AS OF 闪回查询）。
- 严禁 DROP TABLE / TRUNCATE / DELETE 业务数据、严禁 ALTER DATABASE / 实例下线、严禁 GRANT DBA/SUPER。
- 单实例恢复点数量建议 ≤ 业务约定上限（如 10 个）；过多会延长 LSN 保留、影响闪回空间回收。
- 恢复点不构成备份，保留受 ENABLE_FLASHBACK 与闪回空间约束，过期锚点无法闪回，须依赖正式备份恢复。
- 所有变更执行后必须记录恢复点名称与创建时间，纳入变更台账。

## 异常处理
- “闪回未开启 / ENABLE_FLASHBACK=0” → 该参数为静态参数，需走变更窗口重启实例开启，不在本技能范围内强开。
- “恢复点已存在” → 换名或先 DROP 旧点后重建。
- “LSN 过期/不可闪回” → 恢复点锚点已超出可闪回窗口，改用正式备份做时间点恢复（PITR）。
- “权限不足” → 仅授予创建恢复点所需的最小权限，严禁为绕过限制而赋予 SUPER/DBA。
- 创建后实例异常重启 → 恢复点在 OPEN 后仍存在，按名称查询/清理即可。
