---
name: "db-kingbase-sharding-migration"
description: "Kingbase单库到分库分批迁移方案设计技能（只读方案）。核心能力：设计从单库到Citus分片集群的分批迁移方案，覆盖双写过渡、灰度切换、全量+增量数据校验、一致性比对与回滚预案，明确迁移批次划分与停写窗口。适用场景：已完成分片设计、存量单库数据平滑迁移到分片集群。禁用场景：不连接数据库执行迁移操作，仅产出迁移方案。"
version: "v1.0.0"
tags:
  - "db-ops"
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
  - name: "database_name"
    type: "string"
    required: false
    default: ""
    desc: "数据库名称（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 分库分表迁移方案

## 1. 技能概述

本技能用于设计从Kingbase单库到分片集群的数据迁移方案，覆盖全量迁移、增量同步、灰度切换、数据校验与回滚预案。

## 2. 迁移架构设计

```
┌─────────────┐     全量+增量      ┌─────────────────────┐
│  源单库     │ ──────────────────→ │  目标分片集群        │
│ (Kingbase)  │   逻辑复制/CDC      │  (Citus Cluster)    │
└──────┬──────┘                     └──────────┬──────────┘
       │                                       │
       │          ┌──────────────┐             │
       └──────────┤  数据校验    ├─────────────┘
       │          │  对比服务     │             │
       │          └──────────────┘             │
       │                                       │
  ┌────┴────┐                           ┌─────┴─────┐
  │ 应用层   │ ←── 双写/灰度路由 ──→     │  应用层    │
  │ (旧)     │                           │  (新)      │
  └─────────┘                           └───────────┘
```

## 3. 迁移阶段划分

### 阶段1: 全量数据迁移
```bash
# 使用sys_dump分批导出
for table in orders order_items payments; do
  sys_dump -h source_host -U postgres -d appdb \
    -t $table -F c -f ${table}.dump \
    --no-owner --no-privileges -j 4
done

# 在分片集群创建分布式表并导入
psql -h citus_coordinator -U postgres -d appdb <<EOF
  SELECT create_distributed_table('orders', 'user_id', shard_count := 32);
  SELECT create_distributed_table('order_items', 'order_id', shard_count := 32);
  SELECT create_distributed_table('payments', 'order_id', shard_count := 32);
EOF

# 分批导入
for table in orders order_items payments; do
  pg_restore -h citus_coordinator -U postgres -d appdb \
    -t $table ${table}.dump --no-owner -j 4
done
```

### 阶段2: 增量数据同步
```sql
-- 源库创建逻辑发布
CREATE PUBLICATION migration_pub FOR TABLE
  orders, order_items, payments;

-- 目标分片集群创建订阅
CREATE SUBSCRIPTION migration_sub
  CONNECTION 'host=source_host port=54321 dbname=appdb'
  PUBLICATION migration_pub
  WITH (copy_data = false, create_slot = true, slot_name = 'migration_slot');
```

### 阶段3: 双写过渡
```yaml
# 应用层双写配置
write_mode:
  source: true      # 写入源库
  target: true      # 写入目标分片
  read_mode: source # 读源库
  sync_strategy: async  # 异步同步
  fallback: true    # 目标写入失败回退源库
```

### 阶段4: 灰度切换
```yaml
# 灰度路由配置
read_traffic:
  - range: [0%, 10%]    # 首批10%读流量切到分片
    target: shard_cluster
  - range: [10%, 50%]   # 逐步扩大到50%
    target: shard_cluster
  - range: [50%, 100%]  # 全量切换
    target: shard_cluster

write_traffic:
  - phase: dual_write   # 双写验证
    duration: 7d
  - phase: cutover      # 切换写流量
    target: shard_cluster
```

### 阶段5: 数据校验
```sql
-- 行数比对
-- 源库
SELECT 'orders' AS tbl, COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL
SELECT 'payments', COUNT(*) FROM payments;

-- 目标分片集群
SELECT 'orders' AS tbl, COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL
SELECT 'payments', COUNT(*) FROM payments;

-- 抽样数据校验（哈希比对）
-- 源库
SELECT user_id, md5(string_agg(t::text, ',' ORDER BY t))
FROM (
  SELECT user_id, row_to_json(o) AS t
  FROM orders o
  WHERE user_id IN (1, 100, 1000, 10000)
) sub GROUP BY user_id;

-- 目标分片集群（相同查询）
SELECT user_id, md5(string_agg(t::text, ',' ORDER BY t))
FROM (
  SELECT user_id, row_to_json(o) AS t
  FROM orders o
  WHERE user_id IN (1, 100, 1000, 10000)
) sub GROUP BY user_id;
```

## 4. 停写窗口规划

| 步骤 | 操作 | 预计耗时 | 是否停写 |
|------|------|----------|----------|
| 1 | 增量同步追赶 | 5-15分钟 | 否 |
| 2 | 停止源库写入 | 即时 | 是 |
| 3 | 最终增量同步 | 1-5分钟 | 是 |
| 4 | 数据校验 | 5-10分钟 | 是 |
| 5 | 切换应用连接 | 1-2分钟 | 是 |
| 6 | 验证业务功能 | 10-20分钟 | 是 |
| 7 | 恢复服务 | - | 否 |
| **总计** | | **20-50分钟** | |

## 5. 回滚预案

```bash
# 回滚步骤
# 1. 停止应用写入
# 2. 切换应用连接回源库
# 3. 增量回放（从分片到源库）
# 4. 数据校验确认
# 5. 恢复服务

# 紧急回滚命令
kubectl apply -f rollback-source-svc.yaml  # 切回源库Service
```

## 6. 风险评估

| 风险项 | 影响 | 预防措施 |
|--------|------|----------|
| 全量迁移超时 | 迁移窗口延长 | 分批并行导出 |
| 增量同步延迟 | 数据不一致 | 监控lag，延迟<1s才切换 |
| 双写冲突 | 数据错误 | 幂等写入+冲突检测 |
| 分片键不均 | 热点分片 | 提前评估分布 |
| 应用兼容性 | 查询失败 | 预验证跨片查询 |
