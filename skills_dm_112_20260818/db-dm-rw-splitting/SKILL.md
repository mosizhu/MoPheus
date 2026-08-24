---


name: "db-dm-rw-splitting"
description: "达梦数据守护读写分离方案设计技能（只读方案）。核心能力：设计主备读写分离架构、只读备库配置、连接路由策略、一致性与性能权衡分析。适用场景：读多写少场景读扩展、报表查询分流、读写分离架构设计。禁用场景：不修改实例配置、不修改守护进程配置、不修改连接路由配置、仅产出方案与评估结论。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦主库实例地址（host:port）"
  - name: "standby_count"
    type: "string"
    required: false
    default: ""
    desc: "备库数量（可选）"
support_db: dameng
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 数据守护读写分离方案设计

设计达梦数据守护（Data Watch）主备架构下的读写分离方案，覆盖只读备库配置、连接路由策略、一致性与性能权衡。

## 核心能力
- 主备读写分离架构设计（主库写/备库读分流）
- 只读备库配置方案（STANDBY只读模式）
- 连接路由策略（应用层路由/DMAPI路由/中间件路由）
- 一致性与性能权衡分析（同步延迟容忍度评估）
- 读负载均衡与故障转移路由

## 适用场景
- 读多写少场景的读扩展规划
- 报表/分析查询分流到备库
- 读写分离架构设计
- 主备延迟评估与一致性选型

## 禁用场景
- 不修改实例配置
- 不修改守护进程配置
- 不修改连接路由配置
- 不修改应用代码
- 仅产出方案与评估结论

## 推理框架

```text
[用户请求: 达梦读写分离]
    |
    +-- 架构评估 --> 查询主备状态、同步模式、延迟
    |
    +-- 路由方式?
    |     +-- 应用层路由 --> 应用按SQL类型连接不同库
    |     +-- DMAPI路由 --> 达梦API自动读写分离
    |     +-- 中间件路由 --> 通过DMMPP/代理层路由
    |
    +-- 一致性要求?
    |     +-- 强一致 --> 读请求路由到主库（无延迟）
    |     +-- 弱一致 --> 读请求路由到备库（可容忍延迟）
    |     +-- 混合 --> 核心交易强一致 + 报表弱一致
    |
    +-- 延迟评估?
    |     +-- SYNC模式 --> 延迟≈0，可安全读备库
    |     +-- ASYNC模式 --> 延迟>0，需评估容忍度
    |     +-- TIMELY模式 --> 延迟≈0，适合同城
    |
    +-- 故障转移?
    |     +-- 主库故障 --> 守护进程自动切换，读备库变主库
    |     +-- 备库故障 --> 读请求fallback到主库
    |
    +-- 输出: 读写分离方案 + 路由策略 + 延迟评估
```

## 步骤1：当前架构评估

```sql
-- ========== 主备状态检查 ==========
-- 查询主库角色与状态
SELECT NAME AS DB_NAME,
       OPEN_MODE,
       DATABASE_ROLE,
       PROTECTION_MODE,
       PROTECTION_LEVEL
  FROM V$DATABASE;
-- 主库: DATABASE_ROLE=PRIMARY, OPEN_MODE=READ WRITE
-- 备库: DATABASE_ROLE=STANDBY, OPEN_MODE=READ ONLY

-- 查询守护进程状态
SELECT DW_NAME,
       DW_TYPE,
       DW_STATUS,
       DW_SUB_STATUS
  FROM V$DMWATCHER;

-- 查询MAL链路状态
SELECT MAL_NAME,
       MAL_STATUS,
       MAL_HOST,
       MAL_PORT
  FROM V$DMMAL_INFO;

-- ========== 同步延迟检查 ==========
-- 查询备库同步状态
SELECT *
  FROM V$REPLICATION_STATUS
 WHERE REP_TYPE = 'DATA_GUARD';

-- 查询归档同步延迟（主库执行）
SELECT ARCH_DEST,
       ARCH_TYPE,
       ARCH_STATUS,
       ARCH_SEQ,
       (SELECT MAX(SEQUENCE#) FROM V$ARCHIVED_LOG) - ARCH_SEQ AS LAG_SEQ
  FROM V$ARCHIVELOG
 WHERE ARCH_TYPE IN ('REALTIME', 'ASYNC', 'TIMELY');

-- 延迟说明:
-- SYNC(REALTIME): LAG_SEQ应为0（同步完成才返回）
-- ASYNC: LAG_SEQ>0表示有未同步的归档
-- TIMELY: LAG_SEQ应≈0（近似同步）

-- ========== 读负载评估 ==========
-- 查询主库当前会话（评估读写比例）
SELECT
    CASE
        WHEN SQL_TEXT LIKE 'SELECT%' THEN 'READ'
        WHEN SQL_TEXT LIKE 'INSERT%' OR SQL_TEXT LIKE 'UPDATE%' OR SQL_TEXT LIKE 'DELETE%' THEN 'WRITE'
        ELSE 'OTHER' END AS SQL_TYPE,
    COUNT(*) AS session_count
  FROM V$SESSIONS
 WHERE STATUS = 'ACTIVE'
 GROUP BY CASE
        WHEN SQL_TEXT LIKE 'SELECT%' THEN 'READ'
        WHEN SQL_TEXT LIKE 'INSERT%' OR SQL_TEXT LIKE 'UPDATE%' OR SQL_TEXT LIKE 'DELETE%' THEN 'WRITE'
        ELSE 'OTHER' END;
```

## 步骤2：读写分离架构设计

```text
架构方案A：主备读写分离（1主1备）
  主库 (192.168.1.10): 写操作 + 强一致读
  备库 (192.168.2.10): 弱一致读（报表/列表查询）
  同步模式: SYNC 或 TIMELY
  路由方式: 应用层路由（应用配置双数据源）
  适用: 读QPS < 单库上限，单备库可承载读负载

架构方案B：一主多备读扩展（1主N备）
  主库 (192.168.1.10): 写操作 + 强一致读
  备库1 (192.168.2.10): 弱一致读（负载均衡）
  备库2 (192.168.3.10): 弱一致读（负载均衡）
  备库3 (192.168.4.10): 弱一致读（负载均衡）
  同步模式: SYNC(同城备库) + ASYNC(异地备库)
  路由方式: 应用层路由 + 读负载均衡
  适用: 读QPS > 单库上限，需多备库分担

架构方案C：读写分离+容灾混合
  主库 (机房A): 写 + 强一致读
  备库1 (机房B): 弱一致读 + 容灾备
  备库2 (异地C): 异地容灾（ASYNC，通常不参与读）
  同步模式: SYNC(备库1) + ASYNC(备库2)
  适用: 读写分离+异地容灾双重需求
```

## 步骤3：只读备库配置方案

```sql
-- ============================================================
-- 备库只读配置方案（仅产出方案，不执行）
-- ============================================================

-- 备库必须以STANDBY模式运行，OPEN_MODE=READ ONLY
-- 数据守护架构下，备库自动以只读模式打开

-- 验证备库只读状态（在备库执行）
SELECT NAME, OPEN_MODE, DATABASE_ROLE
  FROM V$DATABASE;
-- 预期: OPEN_MODE=READ ONLY, DATABASE_ROLE=STANDBY

-- 备库连接方式:
-- 应用通过独立的连接串连接备库
-- 备库连接串: dm://192.168.2.10:5236

-- 备库只读限制:
-- 1. 不能执行INSERT/UPDATE/DELETE/DDL
-- 2. 可以执行SELECT查询
-- 3. 可以创建临时表（TEMPORARY TABLE）
-- 4. 不能创建普通表/索引/视图
-- 5. 可以查询V$视图

-- 备库性能调优参数建议（仅在方案中标注，不执行修改）:
-- SP_SET_PARA_VALUE(2, 'MAX_SESSIONS', 500);  -- 增大备库最大会话数
-- SP_SET_PARA_VALUE(2, 'MAX_THRDS', 200);     -- 增大备库线程数
-- SP_SET_PARA_VALUE(2, 'SORT_BUF_SIZE', 50);  -- 增大排序缓冲（报表场景）
```

## 步骤4：连接路由策略

```text
路由方案1: 应用层路由（推荐，最灵活）
  实现:
    - 应用配置双数据源: DataSource_Write(主库), DataSource_Read(备库)
    - 写操作使用DataSource_Write
    - 读操作使用DataSource_Read
    - 通过注解或AOP自动路由（如Spring的@DataSource注解）

  优点:
    - 路由精确可控
    - 无需额外中间件
    - 可按业务逻辑灵活切换

  缺点:
    - 需修改应用代码
    - 故障转移需应用感知

  示例配置（Spring Boot）:
    spring.datasource.write.url=jdbc:dm://192.168.1.10:5236
    spring.datasource.read.url=jdbc:dm://192.168.2.10:5236

路由方案2: DMAPI自动读写分离
  实现:
    - 达梦DMAPI支持配置读写分离
    - 客户端连接串配置主备库地址
    - DMAPI自动将SELECT路由到备库，DML路由到主库

  配置示例:
    jdbc:dm://192.168.1.10:5236,192.168.2.10:5236?rwSeparate=1

  优点:
    - 应用无需修改代码
    - 自动路由

  缺点:
    - 路由逻辑不够灵活（仅按SQL类型）
    - 部分复杂SQL可能路由错误

路由方案3: 中间件路由
  实现:
    - 使用达梦数据库代理或第三方中间件
    - 中间件解析SQL并路由到对应库
    - 支持读写分离 + 连接池 + 负载均衡

  优点:
    - 应用完全透明
    - 支持多备库负载均衡

  缺点:
    - 额外中间件运维成本
    - 增加一跳网络延迟
```

## 步骤5：一致性与性能权衡

```sql
-- ========== 一致性延迟评估 ==========

-- 1. 测量备库同步延迟（主库执行）
-- 创建测试表并插入数据
-- CREATE TABLE SYNC_TEST (id INT, insert_time TIMESTAMP);
-- INSERT INTO SYNC_TEST VALUES (1, SYSDATE);
-- COMMIT;

-- 2. 在备库查询延迟
-- SELECT id, insert_time, SYSDATE AS query_time,
--        (SYSDATE - insert_time) * 24 * 60 * 60 AS lag_seconds
--   FROM SYNC_TEST;

-- 3. 持续监控延迟
-- 延迟评估决策表:
-- | 同步模式 | 典型延迟 | 读备库安全性 | 适用场景           |
-- |---------|----------|-------------|-------------------|
-- | SYNC    | 0ms      | 安全        | 核心交易、金融     |
-- | TIMELY  | <10ms    | 较安全      | 同城高可用         |
-- | ASYNC   | >100ms   | 需评估      | 异地容灾、报表     |

-- 4. 查询归档延迟趋势
SELECT
    TO_CHAR(COMPLETION_TIME, 'HH24:MI') AS arch_time,
    COUNT(*) AS arch_count,
    MAX(SEQUENCE#) AS max_seq
  FROM V$ARCHIVED_LOG
 WHERE COMPLETION_TIME > SYSDATE - 1/24  -- 最近1小时
 GROUP BY TO_CHAR(COMPLETION_TIME, 'HH24:MI')
 ORDER BY arch_time;
```

## 步骤6：读负载均衡与故障转移

```text
读负载均衡策略:

  多备库读负载均衡（1主3备）:
    - 轮询(Round Robin): 读请求轮流分配到备库1/2/3
    - 加权轮询: 按备库性能分配权重（如: 备库1=40%, 备库2=30%, 备库3=30%）
    - 最少连接: 优先分配到当前连接数最少的备库
    - 一致性Hash: 同一用户读固定路由到同一备库（利用缓存）

  负载均衡实现:
    方案1: 应用层负载均衡
      - 应用维护备库连接池列表
      - 按策略选择备库连接
    方案2: 负载均衡器
      - 如HAProxy/Nginx TCP负载
      - 配置多备库后端，按策略分发
    方案3: 中间件
      - 达梦代理或第三方中间件内置负载均衡

故障转移路由:

  主库故障:
    1. 守护进程检测主库故障（DW_ERROR_TIME超时）
    2. 自动切换: 备库提升为主库（GLOBAL模式）
    3. 应用写连接自动切换到新主库
    4. 读连接: 原备库已变为主库，新备库（如有）接管读
    5. 如无新备库，读请求fallback到主库

  备库故障:
    1. 读请求路由到其他可用备库
    2. 如所有备库故障，读请求fallback到主库
    3. 应用需实现备库健康检查与自动fallback

  故障转移配置建议:
    - 应用配置健康检查间隔: 5-10秒
    - 故障检测超时: 3次连续失败
    - 恢复后自动重新加入读池
```

## 输出格式

```
=== 达梦读写分离方案 ===
架构: 1主2备读写分离（方案B）
主库: 192.168.1.10:5236 (SYNC, 写+强一致读)
备库1: 192.168.2.10:5236 (SYNC, 弱一致读, 权重50%)
备库2: 192.168.3.10:5236 (TIMELY, 弱一致读, 权重50%)
路由方式: 应用层路由（双数据源+AOP自动路由）
一致性策略:
  - 核心交易: 读主库（强一致）
  - 报表查询: 读备库（弱一致，延迟<10ms）
负载均衡: 加权轮询（备库1=50%, 备库2=50%）
故障转移:
  - 主库故障: 守护进程自动切换(<30s)，应用重连新主库
  - 备库故障: 读请求fallback到主库或另一备库
预期效果: 读QPS提升200%（2备库分担读负载）
```
