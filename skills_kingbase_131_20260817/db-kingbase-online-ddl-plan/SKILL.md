---
name: "db-kingbase-online-ddl-plan"
description: "Kingbase大表在线DDL方案设计技能。核心能力：针对大表DDL生成在线变更方案——sys_repack在线表重建、CREATE INDEX CONCURRENTLY、VACUUM FULL替代方案、锁级别分析与限速参数。适用场景：大表加列/改类型/加索引等需在线变更的方案设计。禁用场景：不直接执行DDL或第三方工具、不修改表数据。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "target_table"
    type: "string"
    required: true
    default: ""
    desc: "目标表名（schema.table）"
  - name: "ddl_type"
    type: "string"
    required: false
    default: ""
    desc: "DDL类型：add_column/modify_column/add_index/rebuild/cluster"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 大表在线DDL方案设计

> 针对大表DDL生成在线变更方案，覆盖 sys_repack 在线表重建、CREATE INDEX CONCURRENTLY、VACUUM FULL替代方案、锁级别分析与限速参数。仅输出方案与命令步骤，不执行DDL。

---

## 一、在线DDL推理框架

```
大表DDL需求
        |
    评估表大小与DDL类型
    /           \
  小表(<1GB)    大表(>1GB)
  |             |
直接DDL         评估在线DDL方案
  |             |
完成            /          \
            sys_repack    CREATE INDEX CONCURRENTLY
            可用           可用
            |              |
          表重建方案        索引方案
            |              |
          锁级别分析     限速参数
            |              |
          输出方案+回滚   输出方案+回滚
```

### 1.1 DDL锁级别矩阵

| DDL操作 | 锁级别 | 阻塞读写 | 在线方案 | 工具 |
|----------|--------|----------|----------|------|
| ADD COLUMN（默认NULL） | 1级锁 | 不阻塞 | 原生支持 | 原生 |
| ADD COLUMN（NOT NULL+默认） | 4级锁 | 阻塞写 | 分步执行 | sys_repack |
| MODIFY COLUMN（类型变更） | 4级锁 | 阻塞读写 | sys_repack | sys_repack |
| ADD INDEX（CONCURRENTLY） | 1级锁 | 不阻塞 | 原生支持 | 原生 |
| ADD INDEX（普通） | 4级锁 | 阻塞写 | 不推荐 | - |
| DROP COLUMN | 4级锁 | 阻塞读写 | sys_repack | sys_repack |
| CLUSTER | 4级锁 | 阻塞读写 | sys_repack | sys_repack |
| VACUUM FULL | 4级锁 | 阻塞读写 | sys_repack | sys_repack |

---

## 二、前置评估查询

```sql
-- 评估表大小
SELECT
    schemaname || '.' || relname AS table_name,
    n_live_tup AS row_count,
    sys_size_pretty(sys_total_relation_size(relid)) AS total_size,
    sys_size_pretty(sys_relation_size(relid)) AS table_size,
    sys_size_pretty(sys_indexes_size(relid)) AS index_size
FROM sys_stat_user_tables
WHERE relname = '{target_table}';

-- 检查表膨胀情况
SELECT
    schemaname,
    relname,
    n_live_tup,
    n_dead_tup,
    round(n_dead_tup::numeric / nullif(n_live_tup, 0) * 100, 2) AS dead_pct,
    last_vacuum,
    last_autovacuum
FROM sys_stat_user_tables
WHERE relname = '{target_table}';

-- 检查现有索引
SELECT
    indexname,
    indexdef,
    sys_size_pretty(sys_relation_size(schemaname || '.' || indexname::text)) AS index_size
FROM sys_indexes
WHERE tablename = '{target_table}'
ORDER BY indexname;

-- 检查是否有长事务（影响DDL）
SELECT pid, usename, application_name, state, xact_start,
       now() - xact_start AS duration
FROM sys_stat_activity
WHERE state <> 'idle'
  AND now() - xact_start > interval '5 minutes'
ORDER BY duration DESC;

-- 检查复制连接（在线DDL需考虑复制延迟）
SELECT application_name, client_addr, state, sync_state
FROM sys_stat_replication;
```

---

## 三、sys_repack在线表重建方案

### 3.1 sys_repack适用场景

| 场景 | 适用性 | 说明 |
|------|--------|------|
| 表重建（消除膨胀） | 推荐 | 在线重建，不阻塞读写 |
| 修改列类型 | 推荐 | 在线变更类型 |
| 添加NOT NULL约束 | 推荐 | 在线添加约束 |
| CLUSTER表 | 推荐 | 在线物理排序 |
| VACUUM FULL替代 | 推荐 | 在线替代VACUUM FULL |

### 3.2 sys_repack执行方案

```bash
# 方案1：sys_repack在线表重建

# 前置检查
# 1. 确认表有主键或唯一索引（sys_repack要求）
# 2. 确认磁盘空间足够（需要表大小+索引大小的额外空间）

# 执行repack（不阻塞读写）
sys_repack -h {host} -p {port} -U {user} -d {db} \
    --table={schema}.{table} \
    --jobs=2 \
    --no-superuser-check

# 限速参数（可选，控制对系统影响）
sys_repack -h {host} -p {port} -U {user} -d {db} \
    --table={schema}.{table} \
    --jobs=2 \
    --sleep-time=0.5

# 回滚方案：sys_repack本身是原子的，如果失败自动回滚
# 如需回退重建后的表，需从备份恢复
```

### 3.3 sys_repack前置条件检查

```sql
-- 检查表是否有主键（sys_repack必须）
SELECT
    tc.table_name,
    kcu.column_name,
    tc.constraint_name
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
WHERE tc.table_name = '{target_table}'
  AND tc.constraint_type = 'PRIMARY KEY';

-- 如果无主键，检查是否有唯一索引（NOT NULL）
SELECT indexname, indexdef FROM sys_indexes
WHERE tablename = '{target_table}'
  AND indexdef LIKE '%UNIQUE%';
```

---

## 四、CREATE INDEX CONCURRENTLY方案

```sql
-- 方案2：在线创建索引（不阻塞写）

-- 步骤1：创建索引（CONCURRENTLY模式，不阻塞DML）
CREATE INDEX CONCURRENTLY idx_{column}_new
    ON {schema}.{table} ({column});

-- 步骤2：验证索引创建成功（检查无效索引）
SELECT
    schemaname,
    relname AS table_name,
    indexrelname AS index_name,
    idx_scan,
    isvalid
FROM sys_stat_user_indexes
WHERE relname = '{target_table}'
ORDER BY indexrelname;

-- 如果索引创建失败（isvalid=false），删除后重建
-- DROP INDEX CONCURRENTLY idx_{column}_new;
-- CREATE INDEX CONCURRENTLY idx_{column}_new ON {schema}.{table} ({column});

-- 回滚方案
-- DROP INDEX CONCURRENTLY idx_{column}_new;
```

---

## 五、分步DDL方案（替代sys_repack）

```sql
-- 场景：添加NOT NULL列（分步执行避免4级锁）

-- 步骤1：添加列（允许NULL，1级锁，不阻塞）
ALTER TABLE {schema}.{table} ADD COLUMN {column} {data_type};

-- 步骤2：批量回填数据（分批UPDATE，带LIMIT）
UPDATE {schema}.{table} SET {column} = {default_value}
WHERE id IN (
    SELECT id FROM {schema}.{table} WHERE {column} IS NULL LIMIT 10000
);

-- 步骤3：设置默认值
ALTER TABLE {schema}.{table} ALTER COLUMN {column} SET DEFAULT {default_value};

-- 步骤4：添加NOT NULL约束（需确认无NULL值）
ALTER TABLE {schema}.{table} ALTER COLUMN {column} SET NOT NULL;

-- 回滚方案
-- ALTER TABLE {schema}.{table} DROP COLUMN {column};
```

---

## 六、变更影响评估

```sql
-- 评估DDL期间复制延迟
SELECT
    application_name,
    client_addr,
    state,
    sync_state,
    sent_lsn - replay_lsn AS lag_bytes
FROM sys_stat_replication;

-- 评估磁盘空间（sys_repack需要额外空间）
SELECT
    schemaname,
    relname,
    sys_size_pretty(sys_total_relation_size(relid)) AS total_size,
    sys_size_pretty(sys_relation_size(relid)) AS table_size
FROM sys_stat_user_tables
WHERE relname = '{target_table}';

-- 监控DDL期间的锁等待
SELECT
    pid,
    usename,
    wait_event_type,
    wait_event,
    state,
    left(query, 200) AS query_text
FROM sys_stat_activity
WHERE wait_event_type = 'Lock'
  AND pid <> sys_backend_pid();
```

---

## 七、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-online-ddl-plan:
- "在线DDL" / "大表DDL" / "表重建" / "online ddl"
- "sys_repack" / "repack" / "CREATE INDEX CONCURRENTLY"
- "大表加列" / "大表加索引" / "大表改类型"
- "VACUUM FULL替代" / "在线表重构" / "锁级别"
```
