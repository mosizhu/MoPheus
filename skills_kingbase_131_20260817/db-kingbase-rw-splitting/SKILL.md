---
name: "db-kingbase-rw-splitting"
description: "Kingbase读写分离与读扩展设计顾问技能。核心能力：依据读写比设计读写分离与读扩展方案，对比sys_repmgr/Patroni/HAProxy路由、读亲和、负载均衡、一致性策略（延迟感知/强制主库）。适用场景：读压力大需扩展、规划读写分离、选择读路由与一致性方案时触发。禁用场景：不部署或配置任何中间件、不修改路由规则。"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "Kingbase实例地址（host:port）"
  - name: "read_write_ratio"
    type: "string"
    required: false
    default: "8:2"
    desc: "读写比（如8:2表示80%读）"
  - name: "read_qps"
    type: "integer"
    required: false
    default: 0
    desc: "当前读QPS（用于扩展规划）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# Kingbase 读写分离与读扩展设计顾问

> 依据读写比设计读写分离与读扩展方案，对比 sys_repmgr/Patroni/HAProxy 路由方案、读亲和、负载均衡、一致性策略。仅产出设计方案与对比建议。

---

## 一、读写分离推理框架

```
读压力大需扩展
        |
    分析读写比
    /           \
  读<50%        读>50%
  |             |
不需要读写分离   需要读写分离
  |             |
参数调优       选择路由方案
索引优化       /          \
            中间件方案     应用层方案
            |             |
          HAProxy/       连接池路由
          PgPool         /
            |             |
          一致性策略     一致性策略
          |             |
          输出方案       输出方案
```

### 1.1 路由方案对比矩阵

| 方案 | 优点 | 缺点 | 适用规模 | 运维成本 |
|------|------|------|----------|----------|
| HAProxy | 成熟稳定、性能好 | 仅L4路由、无SQL感知 | 中小规模 | 低 |
| PgPool-II | SQL感知、连接池 | 单点风险、配置复杂 | 中小规模 | 中 |
| sys_repmgr | 原生生态集成 | 仅故障转移、非路由 | 小规模 | 低 |
| Patroni+HAProxy | 自动故障转移+路由 | 部署复杂 | 中大规模 | 中高 |
| 应用层路由 | 灵活可控 | 开发改造成本 | 任意规模 | 低 |
| ShardingSphere | SQL感知+分片 | 运维复杂 | 大规模 | 高 |

---

## 二、读写分离架构设计

### 2.1 典型架构图

```
应用层
  ├── 写请求 → 主库（RW）
  ├── 读请求 → HAProxy → 备库1（RO）
  │                  → 备库2（RO）
  │                  → 备库3（RO）
  └── 强一致读 → 主库（RW）
```

### 2.2 HAProxy配置方案

```yaml
# HAProxy配置示例（L4 TCP路由）

global:
  log stdout format raw local0
  maxconn 2000

defaults:
  mode tcp
  timeout connect 5s
  timeout timeout 30s

# 写流量（主库）
listen kingbase_write
  bind *:5432
  mode tcp
  default_backend primary_db

# 读流量（备库负载均衡）
listen kingbase_read
  bind *:5433
  mode tcp
  default_backend standby_dbs

backend primary_db
  mode tcp
  server primary 192.168.1.10:54321 check

backend standby_dbs
  mode tcp
  balance roundrobin
  server standby1 192.168.1.11:54321 check
  server standby2 192.168.1.12:54321 check
  server standby3 192.168.1.13:54321 check
```

### 2.3 Patroni+HAProxy方案

```yaml
# Patroni集群管理+HAProxy路由

# Patroni自动管理主备切换
# HAProxy通过健康检查自动路由

# 检查 Patroni REST API 健康状态
backend kingbase_patroni
  mode tcp
  option httpchk
  http-check connect
  http-check send GET /primary HTTP/1.1\r\nHost:\ localhost
  server node1 192.168.1.10:54321 check port 8008
  server node2 192.168.1.11:54321 check port 8008
  server node3 192.168.1.12:54321 check port 8008
```

---

## 三、读扩展规划

### 3.1 备库数量规划

```sql
-- 评估当前读负载
SELECT
    datname,
    blks_hit,
    blks_read,
    round(blks_hit::numeric / nullif(blks_hit + blks_read, 0) * 100, 2) AS hit_ratio_pct,
    tup_returned,
    tup_fetched,
    tup_inserted,
    tup_updated,
    tup_deleted
FROM sys_stat_database
WHERE datname NOT IN ('template0','template1','postgres');

-- 评估连接数
SELECT
    count(*) AS total_connections,
    count(*) FILTER (WHERE state = 'active') AS active_connections,
    count(*) FILTER (WHERE state = 'idle') AS idle_connections,
    count(*) FILTER (WHERE state = 'idle in transaction') AS idle_in_txn
FROM sys_stat_activity
WHERE pid <> sys_backend_pid();
```

### 3.2 备库数量计算

```
读QPS: {read_qps}
单备库承载QPS: {single_node_qps}
所需备库数: ceil({read_qps} / {single_node_qps}) = {need_standbys}

建议备库数: {recommended_standbys}（含冗余）
```

---

## 四、一致性策略设计

### 4.1 一致性方案对比

| 策略 | 实现方式 | 延迟感知 | 适用场景 | 改造成本 |
|------|----------|----------|----------|----------|
| 延迟感知路由 | 查询前检查复制延迟 | 有 | 允许秒级延迟 | 中 |
| 强制主库读 | 写后立即读走主库 | 无 | 强一致需求 | 低 |
| 会话粘性 | 同一会话读写走同一库 | 有 | 会话内一致 | 中 |
| 版本号校验 | 读时校验数据版本 | 有 | 最终一致 | 高 |
| 同步复制 | 使用同步复制模式 | 无 | 零丢失 | 高 |

### 4.2 延迟感知方案

```sql
-- 查询复制延迟
SELECT
    application_name,
    sys_wal_lsn_diff(sent_lsn, replay_lsn) AS lag_bytes,
    now() - sys_last_replay_time AS lag_seconds
FROM sys_stat_replication;

-- 应用层逻辑：
# 读请求前检查延迟
# if lag_seconds < threshold:
#     read from standby
# else:
#     read from primary
```

### 4.3 强制主库方案

```python
# 应用层读写分离逻辑
# 写后N秒内的读请求走主库

WRITE_TIMESTAMP_KEY = {}  # 记录写操作时间

def get_connection(operation_type, key=None):
    if operation_type == 'write':
        conn = primary_pool.getconn()
        if key:
            WRITE_TIMESTAMP_KEY[key] = time.time()
        return conn
    elif operation_type == 'read':
        # 检查是否刚写过
        if key and key in WRITE_TIMESTAMP_KEY:
            if time.time() - WRITE_TIMESTAMP_KEY[key] < 3:  # 3秒内读主库
                return primary_pool.getconn()
        return standby_pool.getconn()  # 否则读备库
```

---

## 五、方案选型决策树

```
读QPS < 1000?
  → 不需要读写分离，优化主库即可

1000 < 读QPS < 5000?
  → 1主2备 + HAProxy
  → 异步复制 + 延迟感知

5000 < 读QPS < 20000?
  → 1主3-5备 + Patroni + HAProxy
  → 异步复制 + 会话粘性

读QPS > 20000?
  → 考虑分布式方案（如KingbaseES集群）
  → 读写分离 + 数据分片
```

---

## 六、推理总结：何时调用本技能

```
用户意图包含以下关键词时激活db-kingbase-rw-splitting:
- "读写分离" / "读扩展" / "读写分流"
- "HAProxy" / "PgPool" / "连接池路由"
- "读路由" / "负载均衡" / "读亲和"
- "一致性策略" / "延迟感知" / "强制主库"
```
