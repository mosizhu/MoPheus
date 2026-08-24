---
name: "db-kingbase-logical-replication"
description: "Kingbase逻辑复制专项技能。核心能力：发布/订阅管理、逻辑复制冲突处理、数据同步状态监控、版本间数据迁移。适用场景：在线数据迁移、跨版本数据同步、数据分发、读写分离。禁用场景：不执行大表初始化数据全量同步（建议结合物理备份）。"
version: "v1.0.0"
tags:
  - "db-modify"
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
  - name: "pub_name"
    type: "string"
    required: false
    default: ""
    desc: "发布名称（可选）"
  - name: "sub_name"
    type: "string"
    required: false
    default: ""
    desc: "订阅名称（可选）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 逻辑复制专项技能

> 负责Kingbase数据库逻辑复制的全生命周期管理。包括发布/订阅创建、冲突处理、同步监控和数据分发。

---

## 〇、Kingbase配置文件命名说明

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

```ini
# 逻辑复制相关配置
wal_level = logical  # 需重启
max_replication_slots = <数量>  # 需重启
max_logical_replication_workers = <数量>  # 需重启
```

---

## 一、推理框架：逻辑复制决策链

```
逻辑复制需求
    |
    v
[步骤1] 配置检查
    | wal_level / max_replication_slots / workers
    v
[步骤2] 拓扑选择
    | 单向 / 双向 / 级联
    v
[步骤3] 创建发布
    | PUBLICATION (主库)
    v
[步骤4] 创建订阅
    | SUBSCRIPTION (备库)
    v
[步骤5] 同步监控
```

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| wal_level | SHOW wal_level; | logical |
| max_replication_slots | SHOW max_replication_slots; | 充足 |
| max_logical_replication_workers | SHOW max_logical_replication_workers; | 充足 |
| 目标表是否有主键 | information_schema | 必须有主键或唯一约束 |
| 网络连通性 | ksql -h | 主备互通 |

### 2.2 逻辑复制参数配置

```sql
-- 关键参数
-- ALTER SYSTEM SET wal_level = 'logical';  -- 需重启
-- ALTER SYSTEM SET max_replication_slots = 10;  -- 需重启
-- ALTER SYSTEM SET max_logical_replication_workers = 4;  -- 需重启
-- ALTER SYSTEM SET max_sync_workers_per_subscription = 2;  -- 需重启
-- ALTER SYSTEM SET max_parallel_apply_workers_per_subscription = 2;  -- V9+，需重启

-- SELECT sys_reload_conf();
```

**回滚**：
```sql
-- ALTER SYSTEM SET wal_level = 'replica';
-- ALTER SYSTEM SET max_replication_slots = <原值>;
-- 其他参数同理
```

### 2.3 发布（PUBLICATION）管理

#### 2.3.1 创建发布

```sql
-- 创建发布（发布所有表）
CREATE PUBLICATION pub_alltables FOR ALL TABLES;

-- 创建发布（指定表）
CREATE PUBLICATION pub_orders FOR TABLE orders, order_items;

-- 创建发布（指定schema）
CREATE PUBLICATION pub_public FOR TABLES IN SCHEMA public;

-- 仅发布INSERT操作
CREATE PUBLICATION pub_insert_only FOR TABLE users WITH (publish = 'insert');
```

#### 2.3.2 修改发布

```sql
-- 添加表到发布
ALTER PUBLICATION pub_orders ADD TABLE users, products;

-- 从发布中移除表
ALTER PUBLICATION pub_orders DROP TABLE users;

-- 修改发布操作类型
ALTER PUBLICATION pub_orders SET (publish = 'insert, update, delete, truncate');
```

#### 2.3.3 删除发布

```sql
-- 删除发布（不影响数据）
DROP PUBLICATION pub_orders;
```

### 2.4 订阅（SUBSCRIPTION）管理

#### 2.4.1 创建订阅

```sql
-- 在备库创建订阅
CREATE SUBSCRIPTION sub_from_pub01
CONNECTION 'host=<主库IP> port=54321 user=repl_user password=<密码> dbname=<dbname>'
PUBLICATION pub_orders;

-- 启用立即复制
-- ALTER SUBSCRIPTION sub_from_pub01 ENABLE;

-- 禁用订阅（暂停同步）
-- ALTER SUBSCRIPTION sub_from_pub01 DISABLE;
```

#### 2.4.2 订阅管理

```sql
-- 刷新订阅（应用pending事务）
ALTER SUBSCRIPTION sub_from_pub01 REFRESH PUBLICATION;

-- 切换复制槽
ALTER SUBSCRIPTION sub_from_pub01 SET (slot_name = 'new_slot_name');

-- 启用/禁用订阅
ALTER SUBSCRIPTION sub_from_pub01 ENABLE;
ALTER SUBSCRIPTION sub_from_pub01 DISABLE;
```

#### 2.4.3 删除订阅

```sql
-- 删除订阅
DROP SUBSCRIPTION sub_from_pub01;
```

### 2.5 冲突处理

#### 2.5.1 冲突类型

| 冲突类型 | 说明 | 解决方式 |
|---------|------|---------|
| 主键冲突 | 双向同步时主键重复 | 应用层避免，更新单向同步 |
| UPDATE丢失 | 双向同步同时更新 | 使用last_update_wins策略 |
| DELETE不存在 | 删除时数据已不存在 | 设置`subscriber_skip_errors = 21000` |

#### 2.5.2 冲突参数配置

```sql
-- 跳过特定错误
ALTER SUBSCRIPTION sub_from_pub01 SET (subscriber_skip_errors = 21000);

-- 设置冲突解决
-- ALTER SUBSCRIPTION sub_from_pub01 SET (subscriber_conflict_logging = 'error');
```

### 2.6 变更后验证

```sql
-- 查看发布状态
SELECT pubname, puballtables, pubinsert, pubupdate, pubdelete, pubtruncate
FROM sys_publication;

-- 查看订阅状态
SELECT subname, subenabled, subconninfo, subslotname, subpublications
FROM sys_subscription;

-- 查看订阅worker状态
SELECT subname, relid, received_lsn, last_msg_send_time, last_msg_receipt_time
FROM sys_stat_subscription;
```

---

## 三、查询/操作SQL章节

### 3.1 复制状态全景查询

```sql
-- 发布列表
SELECT pubname, pubowner::regrole, puballtables,
       pubinsert, pubupdate, pubdelete, pubtruncate
FROM sys_publication
ORDER BY pubname;

-- 订阅列表
SELECT subname, subenabled, subconninfo, subslotname, subsynccommit,
       subpublications, suborigin
FROM sys_subscription
ORDER BY subname;

-- 订阅worker状态
SELECT s.subname, r.relid::regclass AS table_name,
       r.received_lsn, r.last_msg_send_time, r.last_msg_receipt_time,
       r.latest_end_lsn, r.latest_end_time
FROM sys_stat_subscription r
JOIN sys_subscription s ON r.subid = s.oid
ORDER BY s.subname, r.relid::regclass;
```

### 3.2 数据同步延迟监控

```sql
-- 订阅同步延迟（近似）
SELECT s.subname,
       r.received_lsn,
       sys_wal_lsn_diff(sys_current_wal_lsn(), r.received_lsn) AS lag_bytes
FROM sys_stat_subscription r
JOIN sys_subscription s ON r.subid = s.oid
ORDER BY lag_bytes DESC;
```

### 3.3 复制冲突日志

```sql
-- 查看最近冲突（需要开启subscriber_conflict_logging）
SELECT subname, relid::regclass AS table_name, conflict_type,
       conflict_reason, count(*) AS conflict_count
FROM sys_stat_subscription_conflicts
GROUP BY subname, relid, conflict_type, conflict_reason
ORDER BY conflict_count DESC;
```

### 3.4 表复制状态

```sql
-- 已发布的表
SELECT schemaname, tablename
FROM sys_pg_partition_tree(...) -- 部分视图
-- 更简单方式：通过 sys_publication_rel
SELECT pr.prrelid::regclass AS table_name, p.pubname
FROM sys_publication_rel pr
JOIN sys_publication p ON pr.prpubid = p.oid
ORDER BY p.pubname, pr.prrelid::regclass;
```

---

## 四、常见问题排查

| 问题现象 | 可能原因 | 排查方向 |
|---------|---------|---------|
| 订阅创建失败：connection failed | 主备网络不通 | 检查sys_hba.conf和网络 |
| 订阅无法同步 | 表无主键 | 给目标表加主键 |
| 大量冲突 | 双向同步 | 评估为单向同步 |
| 同步延迟大 | 网络/大事务 | 排查网络和大事务 |
| 订阅disable | 错误累计 | 修复后enable |

---

## 五、版本兼容性说明

| 项目 | V8R6 | V9 | 说明 |
|-----|-----|----|------|
| PUBLICATION/SUBSCRIPTION | 支持 | 增强支持 | V9新增并行apply |
| logical decoding | 支持 | 增强 | V9更多输出插件 |
| 双向复制 | 支持 | 增强 | 需应用层处理冲突 |
| 跨版本复制 | 部分 | 支持 | 需验证插件兼容性 |
| 并行apply | 不支持 | 支持 | V9新特性 |

---

## 六、推理总结

本技能聚焦Kingbase逻辑复制全生命周期管理。核心能力：

1. **参数配置**：wal_level=logical等关键参数
2. **发布管理**：CREATE/ALTER/DROP PUBLICATION
3. **订阅管理**：CREATE/ALTER/DROP SUBSCRIPTION
4. **冲突处理**：冲突类型识别与参数调整
5. **同步监控**：延迟、状态、错误日志

**变更能力边界**：
- ✅ 可执行：发布/订阅的创建/修改/删除
- ⚠️ 评估：双向同步冲突方案
- ❌ 不执行：跨集群大规模数据初始化（建议物理备份+逻辑复制结合）

> **适用场景**: 在线数据迁移、跨版本数据同步、读写分离、数据分发
