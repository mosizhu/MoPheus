---
name: "db-kingbase-resource-limit"
description: "Kingbase资源限制与配额管理技能。核心能力：用户级连接限制、内存配额配置、IO限流、CPU资源控制、Statement Timeout配置。适用场景：多租户资源隔离、用户级资源配额、性能限流。禁用场景：不修改全局核心资源参数。"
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
  - name: "username"
    type: "string"
    required: false
    default: ""
    desc: "目标用户名（可选）"
  - name: "dbname"
    type: "string"
    required: false
    default: ""
    desc: "目标数据库名（可选）"
support_db: kingbase
safe_level: "modify"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 资源限制与配额管理技能

> 负责Kingbase数据库用户级、数据库级、会话级的资源限制管理。包括连接限制、内存配额、IO限流、超时控制等。

---

## 〇、Kingbase配置文件命名说明

| 用途 | Kingbase命名 | PostgreSQL命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |

---

## 一、推理框架：资源限制决策链

```
资源限制需求
    |
    v
[步骤1] 范围确定
    | 用户级/数据库级/会话级
    v
[步骤2] 限制维度
    | 连接/内存/IO/超时
    v
[步骤3] 应用ALTER配置
    | ALTER ROLE / ALTER DATABASE / SET
    v
[步骤4] 验证生效
```

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单

| 检查项 | 检查SQL/方法 | 通过标准 |
|--------|-------------|---------|
| 当前用户属性 | sys_roles | 记录当前值 |
| 当前用户连接数 | sys_stat_activity | 不超过新限制 |
| 业务低峰期 | 活跃连接数 | 低峰执行 |

### 2.2 用户级资源限制

#### 2.2.1 连接数限制

```sql
-- 查看当前用户连接限制
SELECT rolname, rolconnlimit
FROM sys_roles
WHERE rolname = '<username>';

-- 设置用户级连接数限制
-- ALTER ROLE <username> WITH CONNECTION LIMIT 50;

-- 取消限制（-1表示无限制）
-- ALTER ROLE <username> WITH CONNECTION LIMIT -1;
```

**回滚**：
```sql
-- ALTER ROLE <username> WITH CONNECTION LIMIT <原值>;
```

#### 2.2.2 用户级内存限制（V9+）

```sql
-- V9+ 支持用户级内存限制
-- ALTER ROLE <username> SET work_mem = '64MB';
-- ALTER ROLE <username> SET maintenance_work_mem = '256MB';

-- 验证
SELECT rolname, setconfig
FROM sys_db_role_setting
JOIN sys_roles ON sys_db_role_setting.setrole = sys_roles.oid
WHERE rolname = '<username>';
```

#### 2.2.3 用户级超时配置

```sql
-- 单语句超时
-- ALTER ROLE <username> SET statement_timeout = '60s';

-- 事务超时
-- ALTER ROLE <username> SET transaction_timeout = '300s';

-- 空闲连接超时
-- ALTER ROLE <username> SET idle_in_transaction_session_timeout = '10min';

-- 锁等待超时
-- ALTER ROLE <username> SET lock_timeout = '30s';
```

### 2.3 数据库级资源限制

```sql
-- 数据库级连接限制（限制单库总连接）
-- ALTER DATABASE <dbname> WITH CONNECTION LIMIT 200;

-- 数据库级默认参数
-- ALTER DATABASE <dbname> SET work_mem = '32MB';
-- ALTER DATABASE <dbname> SET log_min_duration_statement = 1000;

-- 验证
SELECT datname, datconnlimit, datconfig
FROM sys_database
WHERE datname = '<dbname>';
```

### 2.4 会话级资源限制

```sql
-- 当前会话设置（仅本次连接有效）
SET work_mem = '64MB';
SET statement_timeout = '60s';
SET lock_timeout = '30s';

-- 函数内会话设置
-- SET LOCAL 仅在当前事务有效
SET LOCAL statement_timeout = '30s';
```

### 2.5 IO资源控制（V9+）

```sql
-- V9+ 通过 io_method 控制IO模式
SHOW io_method;
SHOW io_workers;
SHOW effective_io_concurrency;

-- IO并发度（仅Linux有效）
-- ALTER SYSTEM SET effective_io_concurrency = 200;
-- SELECT sys_reload_conf();
```

### 2.6 CPU资源控制

```sql
-- 并行查询控制
SHOW max_parallel_workers;
SHOW max_parallel_workers_per_gather;
SHOW max_parallel_maintenance_workers;

-- 调整
-- ALTER SYSTEM SET max_parallel_workers_per_gather = 4;
-- SELECT sys_reload_conf();
```

### 2.7 变更后验证

```sql
-- 验证用户限制
SELECT rolname, rolconnlimit
FROM sys_roles
WHERE rolname = '<username>';

-- 验证数据库限制
SELECT datname, datconnlimit
FROM sys_database
WHERE datname = '<dbname>';

-- 验证连接数
SELECT usename, count(*) AS conn_count
FROM sys_stat_activity
WHERE usename = '<username>'
GROUP BY usename;

-- 验证超时参数生效
SHOW statement_timeout;
SHOW work_mem;
```

---

## 三、查询/操作SQL章节

### 3.1 用户资源使用现状

```sql
-- 用户连接数使用率
SELECT r.rolname,
       r.rolconnlimit,
       count(s.pid) AS current_conns,
       CASE
         WHEN r.rolconnlimit = -1 THEN -1
         ELSE round(count(s.pid)::numeric / r.rolconnlimit * 100, 2)
       END AS usage_pct
FROM sys_roles r
LEFT JOIN sys_stat_activity s ON s.usename = r.rolname
WHERE r.rolcanlogin = true
GROUP BY r.rolname, r.rolconnlimit
ORDER BY current_conns DESC;
```

### 3.2 数据库连接使用

```sql
-- 各数据库连接数与限制
SELECT d.datname,
       d.datconnlimit,
       count(s.pid) AS current_conns
FROM sys_database d
LEFT JOIN sys_stat_activity s ON s.datname = d.datname
WHERE d.datallowconn = true
GROUP BY d.datname, d.datconnlimit
ORDER BY current_conns DESC;
```

### 3.3 用户级参数配置

```sql
-- 用户级参数设置
SELECT r.rolname, setdatabase::regdatabase, setconfig
FROM sys_db_role_setting d
JOIN sys_roles r ON d.setrole = r.oid
WHERE r.rolcanlogin = true
ORDER BY r.rolname, setdatabase::regdatabase;
```

### 3.4 长查询与会话分析

```sql
-- 长时间运行的会话
SELECT pid, usename, datname, state,
       ROUND(EXTRACT(EPOCH FROM (now() - query_start))) AS query_sec,
       ROUND(EXTRACT(EPOCH FROM (now() - xact_start))) AS xact_sec,
       left(query, 100) AS query_preview
FROM sys_stat_activity
WHERE state = 'active'
  AND query_start < now() - interval '5 minutes'
ORDER BY query_start;
```

### 3.5 资源竞争分析

```sql
-- 锁等待分析
SELECT blocked_locks.pid AS blocked_pid,
       blocked_activity.usename AS blocked_user,
       blocking_locks.pid AS blocking_pid,
       blocking_activity.usename AS blocking_user,
       ROUND(EXTRACT(EPOCH FROM (now() - blocked_activity.query_start))) AS wait_sec
FROM sys_locks blocked_locks
JOIN sys_stat_activity blocked_activity ON blocked_locks.pid = blocked_activity.pid
JOIN sys_locks blocking_locks ON blocked_locks.locktype = blocking_locks.locktype
    AND blocked_locks.relation IS NOT DISTINCT FROM blocking_locks.relation
    AND blocked_locks.page IS NOT DISTINCT FROM blocking_locks.page
    AND blocked_locks.tuple IS NOT DISTINCT FROM blocking_locks.tuple
    AND blocking_locks.granted = true
WHERE NOT blocked_locks.granted;
```

---

## 四、推荐资源限制模板

### 4.1 多租户用户限制

| 用户类型 | 连接限制 | work_mem | statement_timeout |
|---------|---------|----------|------------------|
| 应用账号 | 50-100 | 32MB | 60s |
| 报表账号 | 10-20 | 128MB | 600s |
| ETL账号 | 5-10 | 256MB | 3600s |
| 管理员 | 20 | 64MB | 0（无限） |

### 4.2 数据库级限制

| 业务类型 | 连接限制 | log_min_duration |
|---------|---------|-----------------|
| 核心业务库 | 500 | 500ms |
| 报表库 | 100 | 1000ms |
| 测试库 | 50 | 2000ms |

### 4.3 全局超时推荐

```sql
-- 全局推荐超时配置
-- ALTER SYSTEM SET statement_timeout = '0';  -- 全局不限
-- ALTER SYSTEM SET idle_in_transaction_session_timeout = '10min';
-- ALTER SYSTEM SET lock_timeout = '30s';
-- ALTER SYSTEM SET idle_session_timeout = '8h';
-- SELECT sys_reload_conf();
```

---

## 五、常见场景配置

### 5.1 防止慢查询拖垮数据库

```sql
-- 用户级慢查询超时
-- ALTER ROLE app_user SET statement_timeout = '30s';
-- ALTER ROLE app_user SET lock_timeout = '10s';

-- 验证
SHOW statement_timeout;  -- 在该用户下
```

### 5.2 防止OOM

```sql
-- 限制用户内存
-- ALTER ROLE etl_user SET work_mem = '128MB';
-- ALTER ROLE etl_user SET maintenance_work_mem = '512MB';
-- ALTER ROLE etl_user SET temp_file_limit = '10GB';
```

### 5.3 防止连接风暴

```sql
-- 用户级连接限制
-- ALTER ROLE app_user WITH CONNECTION LIMIT 50;

-- 数据库级连接限制
-- ALTER DATABASE core_db WITH CONNECTION LIMIT 200;
```

### 5.4 防止大事务

```sql
-- 事务级超时
-- ALTER ROLE app_user SET transaction_timeout = '300s';
-- ALTER ROLE app_user SET statement_timeout = '60s';
```

---

## 六、版本兼容性说明

| 项目 | V8R6 | V9 | 说明 |
|-----|-----|----|------|
| 用户级连接限制 | 支持 | 支持 | 兼容 |
| 用户级参数设置 | 支持 | 支持 | 兼容 |
| statement_timeout | 支持 | 支持 | 兼容 |
| transaction_timeout | 部分 | 支持 | V9增强 |
| temp_file_limit | 支持 | 支持 | 兼容 |
| IO控制 | 基础 | 增强 | V9更多特性 |
| 并行查询 | 支持 | 增强 | V9更多参数 |

---

## 七、推理总结

本技能聚焦Kingbase资源限制与配额管理。核心能力：

1. **用户级限制**：连接数、内存、超时
2. **数据库级限制**：连接数、默认参数
3. **会话级限制**：运行时SET
4. **IO/CPU控制**：并行度、IO并发
5. **场景化方案**：多租户、慢查询、OOM防护

**变更能力边界**：
- ✅ 可执行：用户/数据库/会话级参数调整（ALTER ROLE/DB/SET）
- ⚠️ 提供方案：全局参数调整需评估
- ❌ 不执行：核心参数在线调整

> **适用场景**: 多租户资源隔离、性能限流、慢查询防护、OOM防护
