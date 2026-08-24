---
name: "db-kingbase-data-migrate-plan"
description: "Kingbase大批量数据迁移/订正方案设计技能。核心能力：针对跨实例大批量数据迁移或订正生成方案——分批策略、传输方式（dump/INSERT...SELECT/逻辑复制）、一致性校验、失败回滚与割接步骤。适用场景：跨实例大表迁移、历史数据归档、批量数据订正方案设计。禁用场景：不直接执行数据迁移/订正、不修改源端结构、不删除数据。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase源实例地址（host:port）"
  - name: "target_host"
    type: "string"
    required: false
    default: ""
    desc: "目标实例地址（跨实例迁移时填写）"
  - name: "target_table"
    type: "string"
    required: false
    default: ""
    desc: "目标表名（schema.table）"
  - name: "migrate_type"
    type: "string"
    required: false
    default: "full"
    desc: "迁移类型：full/incremental/correct/online"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 大批量数据迁移/订正方案设计

> 针对跨实例大批量数据迁移或订正生成方案，覆盖分批策略、传输方式选型、一致性校验、失败回滚与割接步骤。仅产出方案与命令，不执行迁移操作。

---

## 一、迁移方案推理框架

```
需要数据迁移/订正
        |
    分析迁移场景
    /     |     \
  跨实例   同实例   在线不停服
  迁移    订正    迁移
  |        |      |
选传输方式  评估影响  双写过渡
  |        |      |
dump/逻辑  分批    全量+增量
复制/COPY  UPDATE  校验
  |        |      |
设计分批   设计   割接方案
策略      回滚    回滚方案
  |
输出完整方案
```

### 1.1 迁移方式对比矩阵

| 迁移方式 | 适用场景 | 速度 | 一致性 | 停服要求 | 回滚难度 |
|----------|----------|------|--------|----------|----------|
| sys_dump+restore | 全量迁移 | 中 | 快照 | 需停服 | 易 |
| INSERT...SELECT | 同实例/跨库 | 中 | 快照 | 需停服 | 易 |
| COPY导出导入 | 全量迁移 | 快 | 快照 | 需停服 | 易 |
| 逻辑复制 | 在线不停服 | 实时 | 最终一致 | 不停服 | 中 |
| 双写+校验 | 在线不停服 | 实时 | 强一致 | 不停服 | 难 |
| 第三方工具 | 大规模迁移 | 快 | 可选 | 可选 | 中 |

---

## 二、跨实例全量迁移方案

### 2.1 前置检查

```sql
-- 源端检查
SELECT
    schemaname || '.' || relname AS table_name,
    n_live_tup AS row_count,
    sys_size_pretty(sys_total_relation_size(relid)) AS total_size
FROM sys_stat_user_tables
WHERE relname = '{target_table}';

-- 检查主键（迁移必须有主键或唯一索引）
SELECT
    tc.table_name,
    kcu.column_name,
    tc.constraint_name
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
WHERE tc.table_name = '{target_table}'
  AND tc.constraint_type = 'PRIMARY KEY';

-- 检查目标端表结构是否一致
-- 在目标实例执行：
\d+ {target_table}

-- 检查源端是否有长事务（影响dump一致性）
SELECT pid, usename, application_name, state, xact_start,
       now() - xact_start AS duration
FROM sys_stat_activity
WHERE state <> 'idle'
  AND now() - xact_start > interval '5 minutes'
ORDER BY duration DESC;
```

### 2.2 sys_dump全量迁移方案

```bash
# 方案1：sys_dump + sys_restore 全量迁移

# 步骤1：源端dump（一致性快照）
sys_dump -h {source_host} -p {source_port} -U {user} \
    -d {source_db} -t {target_table} \
    --format=custom --file=table.dump \
    --no-owner --no-privileges

# 步骤2：目标端restore
sys_restore -h {target_host} -p {target_port} -U {user} \
    -d {target_db} --data-only table.dump

# 步骤3：一致性校验
# 在源端和目标端分别执行count和checksum
```

### 2.3 COPY导出导入方案

```bash
# 方案2：COPY导出导入（更快，适合大表）

# 源端导出
kb_sys -h {source_host} -p {source_port} -U {user} -d {source_db} \
    -c "\COPY {target_table} TO '/tmp/export.csv' WITH CSV HEADER"

# 目标端导入
kb_sys -h {target_host} -p {target_port} -U {user} -d {target_db} \
    -c "\COPY {target_table} FROM '/tmp/export.csv' WITH CSV HEADER"
```

---

## 三、在线不停服迁移方案（双写+校验+割接）

### 3.1 双写过渡方案

```
阶段1: 全量同步（sys_dump或COPY）
阶段2: 增量同步（逻辑复制/CDC）
阶段3: 数据校验（行数/校验和对比）
阶段4: 双写开启（应用同时写新旧库）
阶段5: 读流量切换（先切读再切写）
阶段6: 写流量切换（停旧库写）
阶段7: 旧库下线
```

### 3.2 一致性校验方案

```sql
-- 行数对比
SELECT count(*) AS row_count FROM {source_table};
SELECT count(*) AS row_count FROM {target_table};

-- 校验和对比（按主键分片）
SELECT
    mod(id, 100) AS shard,
    count(*) AS row_count,
    sum(id) AS id_sum,
    md5(string_agg(id::text, ',' ORDER BY id)) AS checksum
FROM {source_table}
GROUP BY mod(id, 100)
ORDER BY shard;

-- 在目标端执行相同查询对比

-- 抽样校验
SELECT * FROM {source_table}
TABLESAMPLE SYSTEM (0.1)
ORDER BY id LIMIT 100;
```

### 3.3 割接步骤

```
割接窗口：
1. 00:00 停止应用写入
2. 00:01 确认增量同步追平（LSN一致）
3. 00:02 执行最终一致性校验
4. 00:05 切换应用连接到目标库
5. 00:10 验证应用功能正常
6. 00:15 宣布割接完成

回滚方案：
1. 应用回切到源库
2. 通过逻辑复制反向同步增量数据
3. 确认数据一致后下线目标库
```

---

## 四、数据订正方案（同实例）

```sql
-- 场景：批量订正字段值
-- 步骤1：评估影响范围
SELECT count(*) FROM {target_table} WHERE {condition};

-- 步骤2：创建临时备份表
CREATE TABLE {target_table}_backup_YYYYMMDD AS
SELECT * FROM {target_table} WHERE {condition};

-- 步骤3：分批UPDATE（带LIMIT）
BEGIN;
UPDATE {target_table}
SET {column} = {new_value}
WHERE id IN (
    SELECT id FROM {target_table}
    WHERE {condition}
    LIMIT 10000
);
COMMIT;

-- 步骤4：校验
SELECT count(*) FROM {target_table} WHERE {condition};
SELECT count(*) FROM {target_table}_backup_YYYYMMDD;

-- 回滚方案
-- UPDATE {target_table} t
-- SET {column} = b.{column}
-- FROM {target_table}_backup_YYYYMMDD b
-- WHERE t.id = b.id;
```

---

## 五、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-data-migrate-plan:
- "数据迁移" / "跨实例迁移" / "大表迁移"
- "数据订正" / "批量更新" / "数据修正"
- "双写过渡" / "割接" / "在线迁移"
- "一致性校验" / "数据对比" / "checksum"
```
