---
name: "db-kingbase-basic-check"
description: "Kingbase基础巡检与健康检查技能。核心能力：多维度健康指标采集（实例、连接、Shared Buffer、锁、复制、容量、安全、日志、性能、配置）、异常分级评估、基线对比。适用场景：实例健康巡检、交付前检查、周期性健康评估、异常项快速定位。禁用场景：不执行任何修复操作、不修改任何配置参数。"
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
  - name: "report_format"
    type: "string"
    required: false
    default: "markdown"
    desc: "报告格式：markdown/html（可选）"
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-07-24
---

# Kingbase 基础巡检与健康检查

> 以安全方式对Kingbase实例执行多维度健康巡检：采集健康指标、对照阈值分级评估、输出结构化报告。本技能不修改任何数据或配置。

---

## 一、巡检推理框架

1. 连接目标实例（连接失败则记录并跳过，不抛出原始异常栈）
2. 执行10维度安全采集（见第二节SQL）
3. 逐项对照阈值表评估状态：ok / warning / critical / unknown
4. 按 report_format 输出 Markdown 或 HTML 报告（HTML仅本地渲染，不引用任何外部资源）
5. 可选：与历史基线对比，标记异常波动项

---

## 二、标准化轻量变更能力

### 2.1 变更前安全检查清单
[标准模板]

### 2.2 巡检阈值调整

```sql
-- 查看当前巡检涉及的参数配置
SELECT name, setting, unit, short_desc
FROM sys_settings
WHERE name IN (
    'max_connections', 'shared_buffers', 'work_mem',
    'maintenance_work_mem', 'effective_cache_size',
    'autovacuum', 'log_min_duration_statement'
)
ORDER BY name;

-- 提供阈值调整方案（不直接修改数据库配置）
-- 例如：若连接数使用率长期>80%，建议增大max_connections或优化连接池
```

### 2.3 告警规则配置评估

```sql
-- 查看当前性能指标基线
SELECT datname,
       xact_commit, xact_rollback,
       blks_hit, blks_read,
       tup_returned, tup_fetched, tup_inserted, tup_updated, tup_deleted
FROM sys_stat_database
WHERE datname NOT IN ('template0', 'template1');

-- 评估并建议告警阈值（仅输出建议，不自动配置）
-- 连接数告警: active_conn / max_connections > 80%
-- Buffer命中率: (1 - blks_read/(blks_hit+blks_read)) < 95%
-- 死元组比例: n_dead_tup / (n_live_tup+n_dead_tup) > 20%
```

### 2.4 基线参数微调建议

```sql
-- 基于巡检结果提供参数微调建议
-- 1. 若临时文件频繁生成 → 建议增大work_mem
-- 2. 若autovacuum滞后 → 建议调整autovacuum参数
-- 3. 若连接数频繁打满 → 建议增大max_connections或优化应用连接池

-- 所有建议以报告形式输出，由人工确认后执行
```

### 2.5 回滚说明（仅查询，不执行变更）

**回滚说明：** 本技能为巡检类技能，默认不执行任何参数变更。若确需回滚参数，请按以下原则处理：
- `max_connections`、`shared_buffers` 为需重启生效的核心参数，无法通过 `ALTER SYSTEM SET` + `sys_reload_conf()` 在线回滚，须记录原值并在维护窗口重启实例后生效。
- `work_mem` 为热加载参数，可在维护窗口由人工执行 `ALTER SYSTEM SET` 调整（需 `sys_reload_conf()` 生效），本技能不自动执行。

以下查询用于核对当前参数值（仅查询）：
```sql
-- 核对当前参数值，人工比对原值后再决定是否在维护窗口调整
SELECT name, setting, unit
FROM sys_settings
WHERE name IN ('max_connections', 'shared_buffers', 'work_mem')
ORDER BY name;
```

### 2.6 变更后验证
```sql
-- 验证巡检报告输出正常
-- 验证阈值调整生效
SELECT name, setting FROM sys_settings
WHERE name IN ('max_connections', 'shared_buffers', 'work_mem')
ORDER BY name;
```

---

## 三、10维度巡检采集SQL

```sql
-- 1. 连接数检查
SELECT COUNT(*) AS current_conn,
       (SELECT setting::int FROM sys_settings WHERE name = 'max_connections') AS max_conn,
       ROUND(COUNT(*)::numeric / (SELECT setting::int FROM sys_settings WHERE name = 'max_connections') * 100, 1) AS usage_pct
FROM sys_stat_activity
WHERE backend_type = 'client backend';

-- 2. 锁等待检查
SELECT COUNT(*) AS wait_count
FROM sys_locks l1
JOIN sys_locks l2 ON l1.locktype = l2.locktype AND l1.relation = l2.relation
WHERE l1.granted = false AND l2.granted = true;

-- 3. 长事务检查（超过60秒）
SELECT COUNT(*) AS long_trx_count
FROM sys_stat_activity
WHERE state = 'active'
  AND xact_start < NOW() - INTERVAL '60 seconds';

-- 4. 慢查询检查（使用sys_stat_statements）
SELECT COUNT(*) AS slow_count
FROM sys_stat_statements
WHERE mean_exec_time > 1000;

-- 5. 死元组检查
SELECT schemaname, relname, n_live_tup, n_dead_tup,
       ROUND(n_dead_tup::numeric / NULLIF(n_live_tup + n_dead_tup, 0) * 100, 2) AS dead_pct
FROM sys_stat_user_tables
WHERE n_dead_tup > 1000
ORDER BY dead_pct DESC
LIMIT 10;

-- 6. Shared Buffer命中率
SELECT datname,
       blks_hit, blks_read,
       ROUND(blks_hit::numeric / NULLIF(blks_read + blks_hit, 0) * 100, 2) AS hit_rate
FROM sys_stat_database
WHERE datname NOT IN ('template0', 'template1')
ORDER BY hit_rate ASC;

-- 7. 临时文件检查
SELECT datname, temp_files,
       ROUND(temp_bytes::numeric / 1024 / 1024, 2) AS temp_mb
FROM sys_stat_database
WHERE temp_files > 0
ORDER BY temp_bytes DESC;

-- 8. 表膨胀检查（死元组比例高）
SELECT schemaname, relname,
       sys_size_pretty(sys_total_relation_size(schemaname || '.' || relname)) AS size,
       ROUND(n_dead_tup::numeric / NULLIF(n_live_tup + n_dead_tup, 0) * 100, 2) AS dead_pct
FROM sys_stat_user_tables
WHERE n_dead_tup > 10000
ORDER BY dead_pct DESC
LIMIT 10;

-- 9. 复制延迟检查（主库）
SELECT client_addr,
       application_name,
       state,
       sys_size_pretty(sys_wal_lsn_diff(sent_lsn, replay_lsn)) AS replay_lag
FROM sys_stat_replication;

-- 10. 归档状态检查
SELECT archived_count, failed_count,
       last_archived_time, last_failed_time
FROM sys_stat_archiver;
```

## 四、阈值评估表

| 检查项 | 警告阈值 | 严重阈值 | 评估方向 |
|--------|---------|---------|---------|
| 连接使用率 | 70% | 85% | 越高越危险 |
| 锁等待数 | 1 | 5 | 越高越危险 |
| 长事务数 | 1 | 3 | 越高越危险 |
| 慢查询数 | 10 | 50 | 越高越危险 |
| 死元组比例 | 10% | 20% | 越高越危险 |
| Buffer命中率 | 95% | 90% | 越低越危险 |
| 临时文件数 | 10 | 50 | 越高越危险 |
| 复制延迟 | 10MB | 100MB | 越高越危险 |
| 归档失败数 | 1 | 5 | 越高越危险 |

## 五、输出模板

Markdown 报告按以下结构输出（HTML为等价富文本，仅本地渲染）：

```text
# Kingbase 巡检报告
> 实例: {instance_host}:{instance_port} | 时间: {timestamp}
> 概览: 共检查 N 项 | 严重 X 项 | 警告 Y 项 | 正常 Z 项

| 检查项 | 当前值 | 状态 | 阈值 |
|--------|--------|------|------|
| 连接使用率 | 78% | warning | 警告>70% 严重>85% |
| Buffer命中率 | 99.2% | ok | 警告>95% 严重>90% |

## 建议
- critical 项：列出当前值与严重阈值，提示需立即处理
- warning 项：列出当前值与警告阈值，提示建议关注
```

## 六、版本兼容性说明（V8R6 vs V9）

Kingbase V8R6 与 V9 版本在系统视图和函数上存在差异，基础巡检时请注意：

| 项目 | V8R6 | V9 | 说明 |
|------|------|----|------|
| sys_stat_statements 列名 | total_time / mean_time | total_exec_time / mean_exec_time | V9重命名了时间相关列 |
| sys_stat_statements 列名 | stddev_time | stddev_exec_time | V9重命名了标准差列 |
| sys_stat_wal 视图 | 不存在 | 存在 | V9新增WAL统计视图 |
| sys_stat_wal_receiver 列 | 部分列不同 | 列名更丰富 | V9扩充了接收端统计列 |

**适配策略**：
- 巡检采集SQL中涉及 sys_stat_statements 的查询需根据版本选择列名
- V8R6 使用 total_time / mean_time / stddev_time
- V9 使用 total_exec_time / mean_exec_time / stddev_exec_time
- 涉及WAL统计的巡检项，V8R6需通过替代方式采集
- 单条采集SQL因版本差异失败时，该维度标记为 unknown，不影响整体巡检

**版本检测SQL**：
```sql
-- 获取Kingbase版本
SELECT version();

-- 检查sys_stat_statements列名（判断V8R6还是V9风格）
SELECT column_name 
FROM information_schema.columns 
WHERE table_name = 'sys_stat_statements' 
  AND column_name LIKE '%time%'
ORDER BY column_name;
```

## 七、能力边界与关联技能定位

### 本技能定位
全局健康巡检入口，提供10维度概览式健康指标采集与阈值评估。本技能只做采集 + 阈值评估，不做深度诊断和根因分析。

### 与专项技能的边界划分

本技能为健康巡检的"第一入口"，负责快速发现异常并定位方向；发现异常后应引导用户调用对应专项技能做深度分析。

| 检查项 | 本技能（basic-check） | 异常后引导调用的专项技能 |
|--------|----------------------|------------------------|
| 连接数异常 | 概览：连接使用率统计 | db-kingbase-connection-status-query（深度会话分析） |
| 锁等待/死锁 | 概览：锁等待数统计 | db-kingbase-lock-status-query（锁与事务深度诊断） |
| 慢查询 | 概览：慢查询数统计 | db-kingbase-slow-query-find（慢查询与SQL性能分析） |
| Buffer命中率低 | 概览：命中率计算 | db-kingbase-shared-buffer-status-query（共享缓冲区深度分析） |
| 复制延迟 | 概览：延迟字节数 | db-kingbase-replica-delay-check / db-kingbase-ha-status-query |
| 容量/空间 | 概览：表膨胀与死元组 | db-kingbase-capacity-status-query（容量与存储空间深度查询） |
| 安全/权限 | 概览：基础安全维度 | db-kingbase-permission-scan / db-kingbase-password-check |
| 日志/审计 | 概览：归档状态 | db-kingbase-log-audit-show（日志查询与审计查看） |
| 综合故障诊断 | 概览：多维度异常汇总 | db-kingbase-agent-diagnose（智能诊断代理，综合根因分析） |

### 异常/深度分析引导路径
- 当巡检发现单维度异常时，在报告中提示并建议调用对应专项技能做深度分析
- 当多个维度同时出现异常时，建议调用【db-kingbase-agent-diagnose】进行综合故障诊断与根因推理
- 本技能不执行任何修复操作、不修改配置参数，所有调整建议均输出为报告供人工决策

---

## 八、异常处理

- 单条采集SQL失败不影响整体，该维度标记 unknown 后继续其余采集
- 实例连接失败整体返回明确的连接错误信息，不输出数据库原始异常堆栈
- 所有输出均为结构化文本，不引用外部资源、不执行第三方命令，单次执行耗时≤3s
