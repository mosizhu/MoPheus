---
name: "db-mysql-agent-diagnose"
description: "MySQL故障诊断推理与根因分析技能（纯推理层，自包含）。核心能力：6条诊断链推理引擎（连接风暴/CPU高/IO高/复制延迟/慢查询/死锁）、症状到根因的映射、诊断查询参考、诊断结果格式化。适用场景：综合故障诊断、根因分析、诊断链推理、排查方向建议。禁用场景：不连接数据库、不执行任何查询或变更、不修改配置、不执行DDL、不终止（KILL）会话，仅作为自包含的诊断推理与建议层，不涉及任何写操作。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: false
    default: ""
    desc: "MySQL实例地址（仅用于报告上下文标识，本技能不发起连接）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "symptom"
    type: "string"
    required: false
    default: ""
    desc: "故障症状描述（如：连接数暴增/CPU高/复制延迟/慢查询/死锁）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 故障诊断推理引擎（纯推理层）

> 本技能为诊断推理与建议层。根据症状进行根因推理、给出排查方向与变更建议，不发起任何数据库调用。

## 核心能力
- 单一职责：故障诊断推理与根因分析（纯推理，不连接、不执行）。

## 适用场景
- 综合故障诊断、根因分析、诊断链推理、排查方向建议。

## 禁用场景 / 安全边界
- 不连接数据库、不执行任何查询或变更、不修改配置、不执行 DDL、不终止（KILL）会话。
- 任何实际变更/处置均由用户在各自合规的查询或变更工具中完成，本技能仅提供推理与建议。
- 单次推理耗时 ≤3s，无第三方依赖、无外部资源引用、无常驻逻辑、不轮询。

## 诊断链推理引擎

### 症状-根因映射表（仅推理）

| 症状 | 可能根因 | 排查方向（建议） |
|------|---------|----------------------|
| 连接数满 | max_connections不足/空闲连接不释放 | 查连接使用率→按状态统计→分析空闲事务 |
| CPU高 | 慢查询/不良执行计划/索引缺失 | 查活跃查询→慢查询分析→EXPLAIN分析 |
| IO高 | 全表扫描/检查点频繁/死行膨胀 | 查InnoDB IO统计→全表扫描检测→Buffer Pool命中率 |
| 复制延迟 | 网络/备库性能/大事务/DDL | 查复制延迟→备库等待事件→主库大事务 |
| 慢查询 | 索引缺失/统计信息过时/参数不当 | 查慢查询→EXPLAIN→索引建议 |
| 死锁 | 事务冲突/锁顺序不一致 | 查死锁日志→锁等待分析→应用优化建议 |
| 内存不足 | Buffer Pool过大/连接缓冲过高 | 查配置→查活跃查询内存使用 |
| 空间不足 | 数据增长/碎片/日志堆积 | 查库大小→表碎片→Binlog堆积 |

### 诊断链：连接风暴
```
连接数异常
    |
    v
[步骤1] 查询连接使用率（参考）
    SELECT ROUND(Threads_connected / VARIABLE_VALUE * 100, 2)
    FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Threads_connected';
    |
    +-- > 80% → [步骤2] 按状态统计连接
    |       +-- 大量idle → 连接池未关闭/空闲事务
    |       |       → 排查方向：建议应用侧优化连接池、排查未提交事务；
    |       |         提示调整 wait_timeout 参数（由运维按需处置，本技能不执行KILL、不修改参数）
    |       +-- 大量active → 慢查询堆积
    |       +-- 特定IP突增 → 攻击或应用bug
    |
    +-- < 80% → 监控周期性波动
```

### 诊断链：CPU高
```
[步骤1] 查看当前活跃查询（参考）
    SELECT id, user, time, state, info FROM information_schema.processlist WHERE command != 'Sleep';
[步骤2] 查找长时间运行的查询 WHERE time > 60
[步骤3] performance_schema 分析 TOP SQL
    SELECT DIGEST_TEXT, COUNT_STAR, AVG_TIMER_WAIT
    FROM performance_schema.events_statements_summary_by_digest ORDER BY AVG_TIMER_WAIT DESC;
[步骤4] EXPLAIN 确认执行计划
    +-- type=ALL → 全表扫描 → 检查索引/统计信息
    +-- Using filesort → 排序优化 → 检查ORDER BY索引
    +-- Using temporary → 临时表 → 优化GROUP BY/DISTINCT
[步骤5] 给出优化建议（仅建议，不执行变更）
```

### 诊断链：IO高
```
[步骤1] InnoDB IO统计（参考）SHOW STATUS LIKE 'Innodb_data%';
    +-- checkpoint频繁 → 评估增大 innodb_log_file_size 的必要性
[步骤2] 全表扫描检测 SELECT * FROM sys.statements_with_full_table_scans LIMIT 10;
[步骤3] Buffer Pool 命中率 SHOW STATUS LIKE 'Innodb_buffer_pool_read%';
    +-- 命中率低 → 评估增大 Buffer Pool 的必要性
```

### 诊断链：复制延迟
```
[步骤1] 查看延迟（参考）SHOW REPLICA STATUS\G
[步骤2] 检查IO线程状态 → 网络/认证/主库问题
[步骤3] 检查SQL线程状态 → 执行错误/锁冲突
[步骤4] 检查主库大事务 WHERE TIMESTAMPDIFF(SECOND, trx_started, NOW()) > 60
[步骤5] 检查从库性能（CPU/IO高、锁等待）
```

### 诊断链：慢查询
```
[步骤1] 定位慢查询（参考）events_statements_summary_by_digest ORDER BY AVG_TIMER_WAIT DESC
[步骤2] 获取执行计划 EXPLAIN FORMAT=JSON <SQL>;
[步骤3] 分析索引使用（无索引/有索引未用/选择性差）
[步骤4] 优化建议（仅建议）：评估添加索引、重写SQL、ANALYZE TABLE、调整参数
```

### 诊断链：死锁
```
[步骤1] 查看死锁计数器（参考）SHOW STATUS LIKE 'Innodb_deadlocks';
[步骤2] 查看死锁日志 SHOW ENGINE INNODB STATUS\G
[步骤3] 分析死锁模式（双向更新/间隙锁冲突/唯一键冲突/外键检查）
[步骤4] 给出应用侧避免策略（仅建议，不执行变更）
```

## 常用诊断查询参考

以下查询供用户在其合规查询工具中执行，本技能不发起连接：

```sql
-- 连接使用率
SELECT VARIABLE_VALUE AS threads_connected, @@max_connections AS max_connections,
       ROUND(VARIABLE_VALUE / @@max_connections * 100, 2) AS connection_usage_pct
FROM performance_schema.global_status WHERE VARIABLE_NAME = 'Threads_connected';

-- 活跃查询
SELECT id, user, host, db, command, time, state, LEFT(info, 100) AS query_preview
FROM information_schema.processlist WHERE command != 'Sleep' ORDER BY time DESC;

-- 复制延迟
SHOW REPLICA STATUS\G

-- 慢查询 TOP
SELECT DIGEST_TEXT, COUNT_STAR, ROUND(AVG_TIMER_WAIT/1e12, 3) AS avg_sec
FROM performance_schema.events_statements_summary_by_digest ORDER BY AVG_TIMER_WAIT DESC LIMIT 10;

-- 死锁日志
SHOW ENGINE INNODB STATUS\G
```

## 安全风险认知（仅提示，不执行）

| 风险操作 | 风险等级 | 本技能处置 |
|---------|---------|-----------|
| DROP DATABASE / DROP TABLE | 极高 | 不执行，提示由运维按变更流程处置 |
| DELETE/UPDATE 无WHERE | 极高 | 不执行，提示先SELECT确认影响范围 |
| TRUNCATE TABLE | 高 | 不执行 |
| ALTER TABLE 大表 | 高 | 不执行，提示评估 Online DDL/gh-ost |
| KILL 连接 | 高 | 不执行，仅提示排查方向 |

## 异常处理
- 本技能为纯推理层，不发起任何数据库调用，无原始异常栈泄漏风险。
- 若用户提供外部查询结果异常，仅做结构化提示，不暴露底层错误细节。
- 单次推理耗时 ≤3s，无第三方依赖、无外部资源引用、无常驻逻辑、不轮询。
