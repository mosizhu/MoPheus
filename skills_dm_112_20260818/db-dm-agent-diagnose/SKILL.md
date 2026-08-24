---


name: "db-dm-agent-diagnose"
description: "达梦数据库故障诊断推理与根因分析技能（纯推理层，自包含）。核心能力：6条诊断链推理引擎（连接风暴/CPU高/IO高/主备延迟/慢查询/死锁）、症状到根因映射、诊断查询参考。适用场景：综合故障诊断、根因分析、诊断链推理。禁用场景：不连接数据库、不执行任何变更、不修改配置、不终止会话，仅作为诊断推理层。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: false
    default: ""
    desc: "达梦实例地址（仅用于报告上下文标识）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 5236
    desc: "达梦实例端口"
  - name: "symptom"
    type: "string"
    required: false
    default: ""
    desc: "故障症状描述"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦数据库故障诊断推理引擎（纯推理层）

> 本技能为诊断推理与建议层。根据症状进行根因推理、给出排查方向与变更建议，不发起任何数据库调用。

## 核心能力
- 单一职责：故障诊断推理与根因分析（纯推理，不连接、不执行）。

## 禁用场景
- 不连接数据库、不执行任何查询或变更、不修改配置、不终止会话。
- 单次推理 ≤3s，无第三方依赖。

## 诊断链推理引擎

### 症状-根因映射表

| 症状 | 可能根因 | 排查方向 |
|------|---------|---------|
| 连接数满 | max_sessions不足/连接泄漏 | 查v$sessions→按状态统计→分析空闲连接 |
| CPU高 | 慢SQL/不良执行计划/索引缺失 | 查v$sessions活跃→系统视图TOP SQL→EXPLAIN |
| IO高 | 全表扫描/检查点频繁/REDO日志频繁 | 查IO统计→大扫描SQL→Buffer缓存命中率 |
| 主备延迟 | 网络/备库性能/大事务 | 查数据守护状态→备库性能→主库大事务 |
| 慢查询 | 统计信息过时/索引缺失 | 查慢SQL→EXPLAIN→索引建议 |
| 死锁 | 事务冲突/锁顺序不一致 | 查死锁日志→v$lock分析→应用优化 |
| 内存不足 | MEMORY_POOL配置不当/内存泄漏 | 查内存使用→调整内存参数 |
| 空间不足 | 数据增长/归档日志堆积 | 查表空间使用→归档空间检查 |

### 诊断链：连接风暴
```
[步骤1] 查询会话使用率（参考）
    SELECT COUNT(*) AS current_sessions, SF_GET_PARA_VALUE(2,'MAX_SESSIONS') AS max_sessions FROM v$sessions;
    +-- > 80% → 按状态统计 → 分析idle连接
    +-- < 80% → 监控波动
```

### 诊断链：CPU高
```
[步骤1] 查看活跃会话
    SELECT sess_id, sql_text, state, create_time FROM v$sessions WHERE state='ACTIVE';
[步骤2] 查找CPU消耗TOP SQL
    SELECT SQL_TEXT, EXECUTIONS, ELAPSED_TIME FROM v$sqlstat ORDER BY ELAPSED_TIME DESC;
[步骤3] EXPLAIN确认执行计划
    +-- 全表扫描 → 检查索引/统计信息
[步骤4] 给出优化建议
```

### 诊断链：慢查询
```
[步骤1] 慢SQL查询（参考）
[步骤2] 获取执行计划 EXPLAIN <SQL>;
[步骤3] 分析索引使用
[步骤4] 检查统计信息 SELECT TABLE_NAME, LAST_ANALYZED FROM USER_TABLES;
[步骤5] 优化建议：添加索引、收集统计、重写SQL
```

### 诊断链：主备延迟
```
[步骤1] 查看数据守护状态（参考）
    SELECT * FROM v$dmwatcher;
[步骤2] 检查备库恢复状态
    SELECT * FROM v$dm_arch WHERE ARCH_TYPE='REALTIME';
[步骤3] 检查主库大事务
[步骤4] 检查网络延迟
```

## 常用诊断查询参考

```sql
-- 会话统计
SELECT COUNT(*) AS current_sessions FROM v$sessions;
SELECT state, COUNT(*) FROM v$sessions GROUP BY state;

-- 活跃会话
SELECT sess_id, sql_text, state, clnt_ip
FROM v$sessions WHERE state='ACTIVE' ORDER BY create_time;

-- TOP SQL
SELECT SQL_TEXT, EXECUTIONS, ELAPSED_TIME/1000 AS elapsed_ms
FROM v$sqlstat ORDER BY ELAPSED_TIME DESC;

-- 锁等待
SELECT * FROM v$lock WHERE BLOCKED=1;

-- 数据守护状态
SELECT * FROM v$dmwatcher;
```

## 安全风险认知

| 风险操作 | 风险等级 | 本技能处置 |
|---------|---------|-----------|
| DROP DATABASE/TABLE | 极高 | 不执行 |
| DELETE/UPDATE无WHERE | 极高 | 不执行 |
| TRUNCATE TABLE | 高 | 不执行 |
| KILL会话 | 高 | 不执行 |

## 异常处理
- 纯推理层，不发起数据库调用，无异常栈泄漏。
- 单次推理 ≤3s。
