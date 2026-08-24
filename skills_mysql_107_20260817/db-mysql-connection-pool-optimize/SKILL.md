---
name: "db-mysql-connection-pool-optimize"
description: "MySQL连接池与线程管理优化技能（可控轻量变更）。核心能力：连接数使用分析与瓶颈定位、ProxySQL连接池调优、MySQL线程池（Thread Pool）配置优化、连接生命周期管理、连接风暴防护方案、连接复用率分析。适用场景：连接数打满排查、连接池参数调优、连接风暴防护、Thread Pool插件配置、ProxySQL后端连接优化。禁用场景：不修改ProxySQL实例本身配置、不修改max_connections全局参数（归config-tune）、不终止已有连接。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "pool_type"
    type: "string"
    required: false
    default: "mysql"
    desc: "连接池类型：mysql（MySQL Thread Pool）/ proxysql（ProxySQL连接池）/ application（应用侧连接池）"
  - name: "current_qps"
    type: "string"
    required: false
    default: ""
    desc: "当前QPS（如5000），用于评估连接池规格"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 连接池与线程管理优化

> 分析MySQL连接数瓶颈，优化Thread Pool与ProxySQL连接池参数，提供连接风暴防护方案，提升连接复用率。

## 核心能力
- 连接数使用分析与瓶颈定位
- MySQL Thread Pool插件配置优化
- ProxySQL后端连接池调优
- 连接生命周期管理（空闲超时/最大连接时间/连接复用）
- 连接风暴防护方案（限流/熔断/队列）
- 连接复用率分析与提升建议

## 适用场景
- 连接数打满排查（Too many connections）
- 连接池参数调优（Thread Pool / ProxySQL）
- 连接风暴防护
- 应用侧连接池配置评审
- 连接复用率提升

## 禁用场景 / 安全边界
- 不修改ProxySQL实例本身配置（仅输出建议方案）
- 不修改全局max_connections（归db-mysql-config-tune）
- 不终止已有连接（不执行KILL）
- 不修改认证配置

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 当前连接数 | `SHOW STATUS LIKE 'Threads_connected';` | 记录当前值 |
| 最大连接数 | `SHOW VARIABLES LIKE 'max_connections';` | 评估使用率 |
| 线程缓存 | `SHOW STATUS LIKE 'Threads_%';` | 评估缓存命中 |
| 连接错误 | `SHOW STATUS LIKE 'Connection_errors_%';` | 检查连接错误 |
| Aborted连接 | `SHOW STATUS LIKE 'Aborted_%';` | 检查异常断开 |
| Thread Pool状态 | `SHOW VARIABLES LIKE 'thread_pool%';` | 确认是否启用 |

## 1. 连接数使用分析
```sql
-- 连接数概览
SHOW STATUS LIKE 'Threads%';
-- Threads_cached: 线程缓存中的线程数
-- Threads_connected: 当前打开的连接数
-- Threads_created: 创建过的线程总数（若持续增长说明缓存不足）
-- Threads_running: 活跃执行SQL的线程数

-- 连接数使用率
SELECT 
  @@max_connections AS max_conn,
  VARIABLE_VALUE AS current_conn,
  ROUND(VARIABLE_VALUE / @@max_connections * 100, 1) AS usage_pct
FROM performance_schema.global_status
WHERE VARIABLE_NAME = 'Threads_connected';

-- 连接来源统计
SELECT HOST, 
       COUNT(*) AS conn_count,
       SUM(IF(COMMAND='Sleep',1,0)) AS sleep_count,
       SUM(IF(COMMAND='Query',1,0)) AS active_count
FROM information_schema.processlist
GROUP BY HOST
ORDER BY conn_count DESC;

-- 连接复用率分析
SELECT 
  Threads_created,
  Threads_connected,
  Connections,
  ROUND(Threads_created / NULLIF(Connections,0) * 100, 2) AS thread_create_ratio_pct
FROM (
  SELECT 
    MAX(IF(VARIABLE_NAME='Threads_created', VARIABLE_VALUE, 0)) AS Threads_created,
    MAX(IF(VARIABLE_NAME='Threads_connected', VARIABLE_VALUE, 0)) AS Threads_connected,
    MAX(IF(VARIABLE_NAME='Connections', VARIABLE_VALUE, 0)) AS Connections
  FROM performance_schema.global_status
) t;
-- thread_create_ratio_pct 越低说明连接复用越好
-- 理想值 < 5%，如果 > 10% 说明thread_cache_size不足

-- 连接错误统计
SELECT VARIABLE_NAME, VARIABLE_VALUE
FROM performance_schema.global_status
WHERE VARIABLE_NAME LIKE 'Connection_errors_%'
  AND VARIABLE_VALUE > 0
ORDER BY VARIABLE_VALUE DESC;

-- Aborted连接分析
SELECT VARIABLE_NAME, VARIABLE_VALUE,
       CASE 
         WHEN VARIABLE_NAME = 'Aborted_clients' THEN '客户端异常断开（可能超时或被kill）'
         WHEN VARIABLE_NAME = 'Aborted_connects' THEN '连接失败（认证失败或权限拒绝）'
       END AS description
FROM performance_schema.global_status
WHERE VARIABLE_NAME LIKE 'Aborted_%'
  AND VARIABLE_VALUE > 0;
```

## 2. MySQL Thread Pool优化
```sql
-- 检查Thread Pool是否启用
SELECT @@thread_handling;
-- 如果为 'loaded-dynamically' 或 'threads-connected' 说明启用了Thread Pool插件

-- Thread Pool当前配置
SHOW VARIABLES LIKE 'thread_pool%';
-- thread_pool_size: 线程组数量（建议=CPU核心数）
-- thread_pool_min_threads: 每组最小线程数
-- thread_pool_max_threads: 最大线程数
-- thread_pool_idle_timeout: 空闲线程超时（秒）
-- thread_pool_oversubscribe: 超额订阅数

-- Thread Pool状态监控
SELECT * FROM information_schema.TP_THREAD_STATE;
SELECT * FROM information_schema.TP_THREAD_GROUP_STATE;

-- Thread Pool 调优建议
-- | 参数 | 建议值 | 理由 |
-- |------|--------|------|
-- | thread_pool_size | CPU逻辑核心数 | 每个线程组绑定一个CPU核心，减少上下文切换 |
-- | thread_pool_min_threads | 1 | 每组至少保持1个活跃线程 |
-- | thread_pool_max_threads | 连接数上限/线程组数 | 防止过多线程竞争 |
-- | thread_pool_idle_timeout | 60 | 空闲线程60秒后回收 |
-- | thread_pool_oversubscribe | 3 | 允许每组超额3个线程处理突发请求 |

-- 动态调整Thread Pool参数
SET GLOBAL thread_pool_idle_timeout = 60;
SET GLOBAL thread_pool_oversubscribe = 3;
```
**回滚**: `SET GLOBAL thread_pool_idle_timeout = <原值>; SET GLOBAL thread_pool_oversubscribe = <原值>;`

## 3. ProxySQL连接池调优方案
```sql
-- 以下SQL在ProxySQL Admin端口执行（默认6032）
-- 查看后端连接池配置
SELECT hostgroup_id, hostname, port, 
       max_connections, 
       use_ssl, 
       max_latency_ms,
       comment
FROM mysql_servers;

-- 查看后端连接池使用状态
SELECT hostgroup, srv_host, srv_port,
       ConnUsed, ConnFree, ConnOK, ConnERR,
       Queries, Bytes_data_sent, Bytes_data_recv
FROM stats.mysql_connection_pool;

-- ProxySQL连接池关键参数调优
-- | 参数 | 默认值 | 建议值 | 说明 |
-- |------|--------|--------|------|
-- | mysql-max_connections | 1000 | 2000+ | ProxySQL全局最大连接数 |
-- | mysql-default_max_latency_ms | 1000 | 100 | 后端最大延迟（超时标记DOWN） |
-- | mysql-free_connections_pct | 10 | 15-20 | 保持的空闲连接百分比 |
-- | mysql-connection_delay_multiplexing_ms | 0 | 100 | 连接复用延迟（避免事务交叉） |

-- 调整后端连接池大小
UPDATE mysql_servers 
SET max_connections = 100 
WHERE hostgroup_id IN (0, 1);
LOAD MYSQL SERVERS TO RUNTIME;
SAVE MYSQL SERVERS TO DISK;

-- 查看连接复用统计
SELECT hostgroup, srv_host,
       ConnUsed, ConnFree,
       Queries,
       ROUND(Queries / NULLIF(ConnUsed + ConnFree, 0), 0) AS queries_per_conn
FROM stats.mysql_connection_pool
ORDER BY queries_per_conn ASC;
-- queries_per_conn 过低说明连接池过大，过高说明连接池不足
```

## 4. 连接生命周期管理
```sql
-- 空闲连接分析
SELECT ID, USER, HOST, DB, COMMAND, TIME, STATE, INFO
FROM information_schema.processlist
WHERE COMMAND = 'Sleep' AND TIME > 60
ORDER BY TIME DESC;

-- 连接空闲超时配置
SHOW VARIABLES LIKE '%timeout%';
-- wait_timeout: 非交互式连接空闲超时（建议28800即8小时或更短）
-- interactive_timeout: 交互式连接空闲超时
-- max_execution_time: 单条SQL最大执行时间（毫秒）

-- 调优建议
-- 生产环境建议：
-- wait_timeout = 28800（8小时，避免应用连接池中的连接被意外断开）
-- max_execution_time = 30000（30秒，防止单条慢SQL长时间占用连接）

-- 长连接内存监控
SELECT thread.PROCESSLIST_ID AS conn_id,
       thread.PROCESSLIST_USER AS user,
       ROUND(mem.CURRENT_NUMBER_OF_BYTES_USED/1024/1024, 2) AS memory_mb
FROM performance_schema.memory_summary_by_thread_by_event_name mem
JOIN performance_schema.threads thread ON mem.THREAD_ID = thread.THREAD_ID
WHERE thread.PROCESSLIST_ID IS NOT NULL
  AND mem.EVENT_NAME = 'memory/sql/MYSQL_BIN_LOG::LOCK_log'
ORDER BY mem.CURRENT_NUMBER_OF_BYTES_USED DESC
LIMIT 10;
-- 长连接可能导致内存累积，建议定期reset connection
```

## 5. 连接风暴防护方案
```sql
-- 评估连接风暴风险
SELECT 
  @@max_connections AS max_conn,
  VARIABLE_VALUE AS current_conn,
  @@max_user_connections AS max_user_conn,
  @@max_connect_errors AS max_connect_errors
FROM performance_schema.global_status
WHERE VARIABLE_NAME = 'Threads_connected';

-- 连接风暴防护三道防线：
-- 第一道：用户级连接限制（max_user_connections）
-- 第二道：全局连接限制（max_connections）
-- 第三道：连接错误限制（max_connect_errors）

-- 方案A：设置用户级连接限制
ALTER USER 'app_user'@'%' WITH MAX_USER_CONNECTIONS 50;
-- 回滚：ALTER USER 'app_user'@'%' WITH MAX_USER_CONNECTIONS 0;

-- 方案B：设置全局连接数限制（需config-tune配合）
-- SET PERSIST max_connections = 500;
-- 回滚：SET PERSIST max_connections = <原值>;

-- 方案C：ProxySQL限流（在ProxySQL层配置）
-- 设置 mysql-max_connections 防止ProxySQL连接耗尽MySQL

-- 连接风暴监控指标
SELECT 
  VARIABLE_NAME, VARIABLE_VALUE,
  CASE 
    WHEN VARIABLE_NAME = 'Threads_connected' AND VARIABLE_VALUE > @@max_connections * 0.8 THEN 'WARNING'
    WHEN VARIABLE_NAME = 'Threads_running' AND VARIABLE_VALUE > 50 THEN 'WARNING'
    WHEN VARIABLE_NAME = 'Connection_errors_max_connections' AND VARIABLE_VALUE > 0 THEN 'CRITICAL'
    ELSE 'OK'
  END AS status
FROM performance_schema.global_status
WHERE VARIABLE_NAME IN (
  'Threads_connected', 'Threads_running',
  'Connection_errors_max_connections',
  'Aborted_connects'
);
```

## 6. 应用侧连接池配置建议

### HikariCP（Java）推荐配置
```
maximumPoolSize = 20          # 单实例连接池大小（建议不超过50）
minimumIdle = 10              # 最小空闲连接
connectionTimeout = 30000     # 连接获取超时30秒
idleTimeout = 600000          # 空闲连接超时10分钟
maxLifetime = 1800000         # 连接最大生命周期30分钟
leakDetectionThreshold = 60000 # 连接泄漏检测60秒
```

### 连接池大小计算公式
```
pool_size = ((peak_qps * avg_query_time_sec) / threads_per_connection) + buffer
-- 示例: 峰值5000 QPS, 平均查询2ms = 0.002s, 每连接500 QPS
-- pool_size = (5000 * 0.002 / 1) + 5 = 15
-- 实际建议: 15-30（考虑突发流量）
```

## 变更后验证
```sql
-- 验证连接池效果
SHOW STATUS LIKE 'Threads%';
-- Threads_created 不再持续增长 = 缓存有效
-- Threads_connected 在合理范围内 = 连接池有效

-- 验证连接复用率
SELECT 
  MAX(IF(VARIABLE_NAME='Threads_created', VARIABLE_VALUE, 0)) AS threads_created,
  MAX(IF(VARIABLE_NAME='Connections', VARIABLE_VALUE, 0)) AS total_connections,
  ROUND(MAX(IF(VARIABLE_NAME='Threads_created', VARIABLE_VALUE, 0)) / 
        NULLIF(MAX(IF(VARIABLE_NAME='Connections', VARIABLE_VALUE, 0)), 0) * 100, 2) AS create_ratio_pct
FROM performance_schema.global_status;
-- create_ratio_pct < 5% = 优秀
-- create_ratio_pct < 10% = 合格
-- create_ratio_pct > 10% = 需优化（增大thread_cache_size）

-- 验证连接错误
SELECT VARIABLE_NAME, VARIABLE_VALUE
FROM performance_schema.global_status
WHERE VARIABLE_NAME LIKE 'Connection_errors_%'
ORDER BY VARIABLE_VALUE DESC;
```

## 异常处理
- `Too many connections`：检查应用连接池是否泄漏，考虑增大max_connections或减少连接池大小
- `Aborted_connects`持续增长：检查认证配置、防火墙、网络
- `Threads_created`持续增长：增大thread_cache_size
- Thread Pool未生效：确认插件已安装 `SHOW PLUGINS LIKE 'thread_pool%'`
- ProxySQL后端连接异常：检查max_connections和后端健康检查
