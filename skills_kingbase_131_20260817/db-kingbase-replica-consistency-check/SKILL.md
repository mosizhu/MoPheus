---
name: "db-kingbase-replica-consistency-check"
description: "Kingbase主备数据/结构一致性校验技能。核心能力：基于LSN/时间线一致性、关键业务表行数比对、结构(表/索引)清单比对、可选逻辑校验查询方案，输出一致性结论与差异项。适用场景：切换前一致性确认、疑似数据漂移排查、定期一致性巡检。禁用场景：不修复差异、不重算全量checksum、不修改数据。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 54321
    desc: "Kingbase实例端口（默认54321）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

> 负责 Kingbase 主备一致性校验：仅查询比对、不修改数据、不修复差异、不重算全量 checksum、不重启实例。

## 一、推理框架：主备一致性校验链

校验推理按"由物理到逻辑、由粗到细"逐层收敛，流程如下（每一环均为主库 vs 备库的只读比对）：

```
┌───────────────────────────────────────────────────────┐
│ 起点：分别获取主库、备库只读连接信息（host / port / db）│
└───────────────────────────────────────────────────────┘
                          │
                          ▼
┌───────────────────────────────────────────────────────┐
│ ① LSN / 时间线对齐                                      │
│     主库: sys_current_wal_lsn()                         │
│     备库: sys_last_received_lsn() /                    │
│            sys_last_replay_lsn()                        │
│     判定: 差距 ≤ 阈值 ⇒ 物理复制近实时一致               │
└───────────────────────────────────────────────────────┘
                          │
                          ▼
┌───────────────────────────────────────────────────────┐
│ ② 关键业务表行数比对                                    │
│     主库、备库分别 SELECT count(*)                       │
│     判定: 行数相等 ⇒ 数据量一致                          │
└───────────────────────────────────────────────────────┘
                          │
                          ▼
┌───────────────────────────────────────────────────────┐
│ ③ 结构一致性比对                                        │
│     表清单: sys_tables    /  索引清单: sys_indexes      │
│     判定: 元数据清单一致 ⇒ 结构一致                      │
└───────────────────────────────────────────────────────┘
                          │
                          ▼
        ┌─────────────────────────────────────┐
        │ ④ (可选) 逻辑校验                    │
        │   指定表 checksum / 聚合值比对思路    │
        │   仅提供查询方案，不自动全量重算      │
        └─────────────────────────────────────┘
                          │
                          ▼
┌───────────────────────────────────────────────────────┐
│ 终点：汇总一致性结论（一致 / 存在差异）与差异项清单      │
└───────────────────────────────────────────────────────┘
```

## 二、诊断步骤

> 约定：带"主库"的查询在主节点执行，带"备库"的查询在备节点执行；所有查询均为只读 SELECT，请分别在两套连接上各执行一次后做横向比对。

### 步骤 1：确认主备角色与复制链路状态（主库）

```sql
-- 在主库执行：查看下游备库复制状态与时间线
SELECT application_name,
       state,
       sync_state,
       sent_lsn,
       replay_lsn
FROM sys_stat_replication;
```

### 步骤 2：LSN / 时间线对齐（主库 vs 备库）

```sql
-- 在主库执行：当前已持久化写入 WAL 的 LSN 与时间线
SELECT sys_current_wal_lsn() AS primary_current_lsn;
```

```sql
-- 在备库执行：已接收与已回放的 LSN
SELECT sys_last_received_lsn() AS standby_received_lsn,
       sys_last_replay_lsn()   AS standby_replay_lsn;
```

判定要点：比较 `primary_current_lsn` 与 `standby_replay_lsn` / `standby_received_lsn` 的字节级差距；差距在阈值（默认建议 ≤ 1 个 WAL 段或业务可接受的延迟）内视为物理复制近一致。

### 步骤 3：关键业务表行数比对（主库 vs 备库）

```sql
-- 在主库与备库分别执行：关键业务表行数汇总（替换为实际业务表名）
SELECT 't_account' AS tbl, count(*) AS row_count FROM t_account
UNION ALL
SELECT 't_order',   count(*) FROM t_order
UNION ALL
SELECT 't_ledger',  count(*) FROM t_ledger;
```

判定要点：同一表在主备两侧 `row_count` 相等 ⇒ 数据量一致；任一表不等 ⇒ 记为差异项。

### 步骤 4：结构一致性比对（主库 vs 备库）

```sql
-- 在主库与备库分别执行：列出用户表清单
SELECT n.nspname AS schema_name,
       c.relname AS table_name
FROM sys_tables c
JOIN sys_namespace n ON n.oid = c.relnamespace
WHERE n.nspname NOT IN ('sys', 'information_schema')
  AND c.relkind = 'r'
ORDER BY n.nspname, c.relname;
```

```sql
-- 在主库与备库分别执行：列出索引清单
SELECT n.nspname AS schema_name,
       c.relname AS index_name,
       t.relname AS table_name
FROM sys_indexes i
JOIN sys_tables c ON c.oid = i.indexrelid
JOIN sys_tables t ON t.oid = i.indrelid
JOIN sys_namespace n ON n.oid = c.relnamespace
WHERE n.nspname NOT IN ('sys', 'information_schema')
ORDER BY n.nspname, t.relname, c.relname;
```

判定要点：将两侧结果集按 (schema_name, table_name) / (schema_name, index_name, table_name) 做集合比对；清单不完全一致 ⇒ 记为结构差异项。

### 步骤 5：（可选）逻辑校验查询思路

```sql
-- （可选）逻辑校验查询思路：按主键分片比对主备聚合值
-- 仅提供查询方案，本技能不自动执行全量 checksum 重算
-- 示例：对 t_order 按 order_id 分片，主备分别执行后比对
SELECT count(*)                  AS cnt,
       coalesce(sum(amount), 0)  AS sum_amount
FROM t_order
WHERE order_id BETWEEN :lo AND :hi;
```

判定要点：同一分片在主备两侧 `cnt` 与 `sum_amount` 相等 ⇒ 该分片逻辑一致；不等 ⇒ 记为逻辑差异项，交人工进一步定位。

## 三、输出解读

一致性结论依据下列规则逐层判定，最终汇总为 **一致** 或 **存在差异（附差异项清单）**：

1. **LSN 对齐**：`primary_current_lsn` 与 `standby_replay_lsn` 差距 ≤ 阈值 ⇒ 物理复制近实时一致；超出阈值 ⇒ 提示复制延迟（视业务容忍度判定风险等级，不直接标为数据差异）。
2. **行数比对**：主备同一业务表 `count(*)` 相等 ⇒ 数据量一致；任意表不等 ⇒ 列为"数据差异项"。
3. **结构比对**：表 / 索引清单完全一致 ⇒ 结构一致；缺表、缺索引或多余对象 ⇒ 列为"结构差异项"。
4. **逻辑校验（可选）**：分片聚合值一致 ⇒ 该分片逻辑一致；不等 ⇒ 列为"逻辑差异项"。
5. **总判定**：以上各环节均无差异 ⇒ 输出"主备一致"；任一环节存在差异 ⇒ 输出"存在差异"并附差异项清单（含对象名、差异类型、主备取值）。

> 注意：本技能仅输出结论与差异项，**不修复**任何差异，修复动作由后续运维流程处理。

## 四、安全边界

- **安全等级 `safe_level: query`**：本技能仅执行只读查询与结果比对，所有语句均为 `SELECT`，不写入、不修改、不删除任何数据。
- **禁止场景（一律不执行）**：
  - 无 DML：不执行任何数据增删改语句，不写入、不修改、不删除数据。
  - 不修复差异：发现差异仅报告，不自动执行修复或补偿写入。
  - 不改参数：不调整实例运行参数，不重载实例配置。
  - 不重启实例：不执行实例关机 / 重启命令。
  - 不重算全量 checksum：逻辑校验仅提供查询方案，不主动触发全量校验和重算。
  - 不修改结构 / 权限：不调整库表结构或库级权限配置。
  - 不调整集群运行态：不更改集群成员状态，不中断已有数据库连接。
- 连接信息中**不出现明文口令**，口令通过环境变量或交互式输入提供。
