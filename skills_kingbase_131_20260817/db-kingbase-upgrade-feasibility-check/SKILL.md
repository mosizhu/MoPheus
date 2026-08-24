---
name: "db-kingbase-upgrade-feasibility-check"
description: "KingbaseES 升级可行性核查技能。基于当前版本、目标版本、扩展/自定义对象、磁盘空间、停机窗口与废弃参数，评估大/小版本升级是否可行，输出 Go/No-Go 结论与前置整改清单。适用场景：V8R6→V9 等大版本升级前的可行性评审、升级阻塞项排查、停机窗口与回滚可行性评估。禁用场景：不执行 sys_upgrade 升级、不修改实例配置、不启停实例、不做实际数据搬迁"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
  - name: current_version
    type: string
    description: "当前版本，如 V8R6"
    required: false
  - name: target_version
    type: string
    description: "目标版本，如 V9"
    required: false
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# KingbaseES 升级可行性核查

## 一、可行性核查框架

```
版本路径合法性 → 扩展兼容 → 自定义对象 → 磁盘/空间 → 停机窗口 → 回滚可行性 → Go/No-Go
```

## 二、版本路径合法性

| 当前 | 目标 | 路径 | 说明 |
|------|------|------|------|
| V8R6 Cx | V8R6 Cy | 小版本原地升级 | 安装补丁 |
| V8R6 | V9 | 大版本升级 | sys_upgrade 或逻辑迁移 |
| V8R3 | V8R6 | 跨小版本 | 需逐级 |
| V8R2 | V9 | 跨大版本 | 逐级或逻辑迁移 |

> 大版本升级优先用 `sys_upgrade`；Oracle 兼容模式下需额外核对 `plsql` 对象与 `ora_*` 参数。

## 三、前置检查清单（只读查询）

```sql
-- 版本与编码
SELECT version();
SHOW server_encoding;
SHOW lc_collate;

-- 已安装扩展（需确认目标版本是否仍支持）
SELECT extname, extversion, nspname AS schema
FROM sys_extension e
JOIN sys_namespace n ON e.extnamespace = n.oid
ORDER BY extname;

-- 自定义类型/域/枚举
SELECT n.nspname, t.typname, t.typtype
FROM sys_type t
JOIN sys_namespace n ON t.typnamespace = n.oid
WHERE n.nspname NOT IN ('sys_catalog','information_schema','sys_toast')
  AND t.typtype IN ('c','d','e');

-- 自定义函数/过程（含 plsql）
SELECT n.nspname, p.proname, l.lanname
FROM sys_proc p
JOIN sys_namespace n ON p.pronamespace = n.oid
JOIN sys_language l ON p.prolang = l.oid
WHERE n.nspname NOT IN ('sys_catalog','information_schema');

-- 触发器（升级后可能需重建）
SELECT c.relname, t.tgname
FROM sys_trigger t
JOIN sys_class c ON t.tgrelid = c.oid
JOIN sys_namespace n ON c.relnamespace = n.oid
WHERE n.nspname NOT IN ('sys_catalog','information_schema') AND NOT t.tgisinternal;

-- 复制槽（大版本升级前需处理）
SELECT slot_name, plugin, slot_type, active, restart_lsn
FROM sys_replication_slots;

-- 废弃参数（仅列出非默认来源）
SELECT name, setting, source
FROM sys_settings
WHERE source NOT IN ('default','override')
  AND name LIKE '%deprecated%';
```

## 四、磁盘与空间评估

```bash
# 数据目录大小（sys_controldata 读取控制文件，只读）
sys_controldata -D $DATA | grep -i "cluster state"
du -sh $DATA
# sys_upgrade --link 模式：新旧目录需共存，确认目标盘剩余空间 > 数据目录大小
# 非 --link 模式：需额外一份数据拷贝空间
```

## 五、停机窗口分析

| 方式 | 停机 | 风险 | 回滚 |
|------|------|------|------|
| 原地补丁(CU) | 5-15min | 低 | 较易 |
| sys_upgrade | 30-120min | 中 | 需保留旧目录 |
| 逻辑导出导入 | 1h~数h | 低 | 易 |
| 流复制滚动升级 | 接近零停机 | 低 | 易 |

## 六、回滚可行性

- 升级前必须 `sys_basebackup` 全量物理备份；
- `sys_upgrade` 未使用 `--link` 时，旧数据目录保留可直接回退；
- 使用 `--link` 后旧目录失效，**不可回滚到旧版**，须依赖物理备份；
- 升级失败：启动旧版本实例即可回退（旧目录完好前提下）。

## 七、Go/No-Go 判定

| 等级 | 条件 | 结论 |
|------|------|------|
| 致命 | 存在不支持的扩展/自定义类型、磁盘不足 | No-Go |
| 严重 | 复制槽未清理、停机窗口不足 | 条件 Go |
| 提示 | 少量参数调整、统计信息重建 | Go |

## 八、与 version-upgrade-plan 衔接

- 本技能产出**可行性结论与整改清单**（是否可升）；
- version-upgrade-plan 在确认可行后给出完整升级执行方案与 runbook。
