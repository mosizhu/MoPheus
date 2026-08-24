---
name: "db-kingbase-xid-wraparound-query"
description: "Kingbase事务ID(XID)回卷风险监控技能。核心能力：查询各库datfrozenxid年龄、MultiXact年龄、最老活跃事务、表级冻结年龄、冻结相关参数。适用场景：XID回卷(事务ID耗尽)预警、冻结风暴排查、长事务阻挡冻结分析。禁用场景：不执行VACUUM FREEZE、不修改冻结参数。"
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
  - name: "db_name"
    type: "string"
    required: false
    default: ""
    desc: "目标数据库名（可选，默认全部可连接库）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# db-kingbase-xid-wraparound-query

## 一、推理框架

```text
[用户请求]
    |
    +-- 查询XID回卷风险? --> 执行 age(datfrozenxid) 按库排序
    +-- 查询MultiXact年龄? --> 执行 age(datminmxid)
    +-- 最老活跃事务? --> 执行 sys_stat_activity WHERE backend_xmin IS NOT NULL
    +-- 表级冻结年龄? --> 执行 sys_class age(relfrozenxid)
    +-- 冻结参数? --> 执行 sys_settings freeze 相关
    +-- 执行VACUUM FREEZE? --> 超出范围，仅输出预警
    +-- 其他? --> 匹配SQL章节
```

决策逻辑说明：
- Kingbase 事务ID为32位，环绕上限约21亿(2e9)；超过 autovacuum_freeze_max_age 未冻结会触发强制 freeze，极端情况导致实例只读/停机
- 长事务（backend_xmin 长期不释放）会阻挡最老事务ID推进，是回卷风险的主因
- 本技能仅做风险监控与预警，不执行 VACUUM FREEZE，不修改冻结参数

## 二、查询/操作SQL章节

### 2.1 各库事务ID年龄与回卷风险

```sql
-- 各库 datfrozenxid 年龄（环绕上限约 2e9；告警线常取 1.5e9 / 4亿）
SELECT datname,
       age(d.datfrozenxid) AS oldest_xid_age,
       sys_size_pretty(sys_database_size(d.datname)) AS db_size,
       round(age(d.datfrozenxid)::numeric / 2000000000 * 100, 2) AS pct_of_wraparound,
       (SELECT setting::bigint FROM sys_settings WHERE name='autovacuum_freeze_max_age') AS freeze_max_age
FROM sys_database d
WHERE d.datallowconn
ORDER BY oldest_xid_age DESC;

-- 高风险的库（年龄超过 freeze_max_age 的 80%）
SELECT datname, age(datfrozenxid) AS oldest_xid_age,
       (SELECT setting::bigint FROM sys_settings WHERE name='autovacuum_freeze_max_age') AS freeze_max_age
FROM sys_database
WHERE datallowconn
  AND age(datfrozenxid) > 0.8 * (SELECT setting::bigint FROM sys_settings WHERE name='autovacuum_freeze_max_age')
ORDER BY oldest_xid_age DESC;
```

### 2.2 MultiXact 年龄

```sql
-- 多事务ID(MultiXact)年龄（同样存在回卷风险）
SELECT datname, age(datminmxid) AS multixact_age
FROM sys_database
WHERE datallowconn
ORDER BY multixact_age DESC;
```

### 2.3 最老活跃事务（可能阻挡冻结）

```sql
-- 查询持有最老 backend_xmin 的会话（长事务/空闲事务是元凶）
SELECT pid, usename, datname, state, backend_xmin,
       age(backend_xmin) AS xmin_age,
       now() - xact_start AS xact_duration,
       now() - state_change AS idle_duration,
       left(query, 80) AS query_preview
FROM sys_stat_activity
WHERE backend_xmin IS NOT NULL
ORDER BY age(backend_xmin) DESC;

-- 空闲事务（idle in transaction）中持有旧 xmin 的会话
SELECT pid, usename, datname,
       age(backend_xmin) AS xmin_age,
       now() - state_change AS idle_duration,
       left(query, 80) AS query_preview
FROM sys_stat_activity
WHERE state = 'idle in transaction'
  AND backend_xmin IS NOT NULL
ORDER BY age(backend_xmin) DESC;
```

### 2.4 表级冻结年龄（TOP 风险表）

```sql
-- 表级 relfrozenxid 年龄（最老的表优先关注）
SELECT c.oid::regclass AS relname, c.relkind,
       age(c.relfrozenxid) AS rel_xid_age,
       age(c.relminmxid) AS rel_multixact_age,
       sys_size_pretty(sys_total_relation_size(c.oid)) AS size
FROM sys_class c
WHERE c.relkind IN ('r', 'm', 't')
  AND c.relfrozenxid <> 0
ORDER BY rel_xid_age DESC
LIMIT 30;
```

### 2.5 冻结相关参数

```sql
-- 查询冻结相关参数
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name IN ('autovacuum_freeze_max_age', 'vacuum_freeze_min_age',
               'vacuum_freeze_table_age', 'autovacuum_multixact_freeze_max_age',
               'vacuum_multixact_freeze_min_age', 'vacuum_multixact_freeze_table_age',
               'old_snapshot_threshold')
ORDER BY name;
```

## 三、版本兼容性说明（V8R6 vs V9）

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_database.datfrozenxid | 支持 | 支持 | 库级最老冻结XID |
| sys_class.relfrozenxid | 支持 | 支持 | 表级冻结XID |
| sys_stat_activity.backend_xmin | 支持 | 支持 | 会话最旧快照XID |
| 冻结参数 | 支持 | 支持 | 基本一致 |

**适配策略**：
- age(datfrozenxid) 为通用函数，两版本一致
- 环绕上限 2^31 ≈ 21.47 亿，告警阈值建议 freeze_max_age 的 80%

## 四、能力边界与关联技能定位

### 本技能定位
Kingbase 事务ID(XID)回卷风险专项监控技能。负责库级/表级冻结年龄、MultiXact 年龄、长事务阻挡分析，用于回卷预警。

### 与关联技能的边界划分
- 与 autovacuum-status-query：autovacuum 关注死元组清理，本技能关注 XID 冻结与回卷，二者互补
- 与 long-tx（connection-status-query）：长事务查询在其内，本技能聚焦其对冻结的阻挡影响
- 与 basic-check：basic-check 巡检可引导调用本技能做回卷专项预警

## 五、推理总结

本技能聚焦 Kingbase XID 回卷风险监控。核心覆盖维度：
- 库级：age(datfrozenxid) 与回卷百分比
- 多事务：age(datminmxid)
- 阻挡源：sys_stat_activity.backend_xmin 最老事务（长事务/空闲事务）
- 表级：age(relfrozenxid) TOP 风险表
- 参数：autovacuum_freeze_max_age 等

本技能严格为"查询/预警"定位能力：
- 不执行 VACUUM FREEZE
- 不修改冻结参数；冻结处置由 DBA 在维护窗口执行，本技能仅输出风险等级与阻挡源
