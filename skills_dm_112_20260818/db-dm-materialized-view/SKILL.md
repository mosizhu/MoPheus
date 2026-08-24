---

name: "db-dm-materialized-view"
description: "达梦物化视图管理技能。核心能力：CREATE MATERIALIZED VIEW创建物化视图、REFRESH COMPLETE/FAST刷新、查询重写(QUERY REWRITE)评估、轻量建/刷新(可回滚DROP MATERIALIZED VIEW)。适用场景：报表预聚合加速、跨表汇总查询优化、只读分析场景。禁用场景：不修改基表数据、不在业务高峰刷新大表视图、不创建物化视图日志以外的基表结构变更、不赋予SYSDBA等高危权限。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 5236
    desc: "达梦实例端口"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 物化视图管理

管理达梦物化视图（Materialized View），用于报表预聚合、跨表汇总加速与只读分析场景。仅执行轻量、可回滚的视图创建与刷新，不修改基表业务数据。

## 核心能力
- CREATE MATERIALIZED VIEW 创建物化视图
- BUILD IMMEDIATE / BUILD DEFERRED 构建时机
- REFRESH COMPLETE / FAST 刷新方式
- 查询重写（ENABLE QUERY REWRITE）评估
- 轻量建/刷新，可回滚（DROP MATERIALIZED VIEW）

## 适用场景
- 报表/看板预聚合加速
- 跨多表汇总查询的性能优化
- 只读分析库、数据集市的派生表
- 降低重复大聚合的代价

## 禁用场景
- 不修改基表业务数据
- 不在业务高峰对大表物化视图执行全量刷新
- 不执行基表 DDL（物化视图日志创建会改动基表，作为可选参考且仅在授权时）
- 不赋予 SYSDBA / DBA 等高危权限
- 仅建视图/刷新等轻量可控变更，自包含、单一职责

## 查询现有物化视图

```sql
-- 查询物化视图概况
SELECT OWNER,
       MVIEW_NAME,
       REFRESH_MODE,
       REFRESH_METHOD,
       REWRITE_ENABLED,
       LAST_REFRESH_TYPE,
       LAST_REFRESH_DATE
  FROM DBA_MVIEWS
 WHERE OWNER NOT IN ('SYS','SYSTEM','SYSDBA')
 ORDER BY OWNER, MVIEW_NAME;

-- 查询物化视图定义
SELECT OWNER, MVIEW_NAME, QUERY
  FROM DBA_MVIEWS
 WHERE OWNER = UPPER('&schema_name')
   AND MVIEW_NAME = UPPER('&mview_name');

-- 查询查询重写参数
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('QUERY_REWRITE_ENABLED','QUERY_REWRITE_INTEGRITY');
```

## 创建物化视图

```sql
-- 创建预聚合物化视图（立即构建、按需全量刷新、开启查询重写）
CREATE MATERIALIZED VIEW mv_region_sales
BUILD IMMEDIATE
REFRESH COMPLETE
ON DEMAND
ENABLE QUERY REWRITE
AS
  SELECT region,
         TRUNC(sale_date,'MM') AS month,
         COUNT(*)               AS cnt,
         SUM(amount)            AS total_amt
    FROM sales_huge
   GROUP BY region, TRUNC(sale_date,'MM');
```

```sql
-- 延迟构建（建后手动首次刷新）
CREATE MATERIALIZED VIEW mv_region_sales_def
BUILD DEFERRED
REFRESH COMPLETE
ON DEMAND
DISABLE QUERY REWRITE
AS
  SELECT region, COUNT(*) AS cnt, SUM(amount) AS total_amt
    FROM sales_huge
   GROUP BY region;
```

> 说明：FAST 刷新需先在基表上创建物化视图日志（会对基表增加日志结构，属基表变更，仅在明确授权且评估后执行）；本技能默认采用 COMPLETE 刷新以保持轻量与可控。

## 刷新物化视图

```sql
-- 方式一：调用 DBMS_MVIEW 包（推荐，支持 C=COMPLETE / F=FAST）
-- CALL DBMS_MVIEW.REFRESH('MV_REGION_SALES', 'C');

-- 方式二：直接刷新（达梦支持语法）
-- REFRESH MATERIALIZED VIEW mv_region_sales;

-- 刷新后校验
SELECT MVIEW_NAME,
       LAST_REFRESH_TYPE,
       LAST_REFRESH_DATE
  FROM DBA_MVIEWS
 WHERE MVIEW_NAME = UPPER('&mview_name');
```

## 查询重写说明

```sql
-- 开启查询重写（会话级，用于验证重写是否生效）
-- ALTER SESSION SET QUERY_REWRITE_ENABLED = TRUE;

-- 通过执行计划确认原查询被重写为命中物化视图
-- EXPLAIN SELECT region, SUM(amount) FROM sales_huge GROUP BY region;
-- 计划中若见 MAT_VIEW REWRITE ACCESS 即表示命中
```

## 变更前检查清单
1. 确认基表存在且数据基本稳定（分析/报表场景）
2. 确认物化视图名称与 SCHEMA 不冲突
3. 确认刷新方式：大表优先 COMPLETE + 维护窗口，避免业务高峰
4. 确认查询重写需求与 QUERY_REWRITE_ENABLED 参数
5. 确认不改动基表结构（FAST 刷新所需的 MVIEW LOG 另行评估授权）
6. 确认回滚语句（DROP MATERIALIZED VIEW）已备好
7. 确认不赋予任何高危权限

## 回滚方案

```sql
-- 回滚：删除物化视图（不影响基表数据）
-- DROP MATERIALIZED VIEW &schema_name..&mview_name;

-- 若曾创建物化视图日志（评估授权后才做），同步清理：
-- DROP MATERIALIZED VIEW LOG ON &schema_name..&base_table;
```

## 安全边界
- 安全等级 modify，仅 CREATE MATERIALIZED VIEW / REFRESH 等轻量变更
- 禁止修改基表业务数据、禁止基表 DDL（除非明确授权评估）
- 禁止授予 SYSDBA/DBA 等高危权限
- 任何变更均提供可回滚 DROP MATERIALIZED VIEW 方案

## 异常处理
- 视图已存在（-2103）：先校验 DBA_MVIEWS，确认非误建后再决定重命名或放弃
- 基表不存在/权限不足：确认基表与 SELECT 权限
- FAST 刷新报无物化视图日志：本技能默认 COMPLETE；如需 FAST 须先建日志（基表变更，另行评估）
- 刷新超时/资源不足：移至维护窗口，或缩小刷新范围分批
- 任何异常中止时，以回滚方案 DROP MATERIALIZED VIEW 恢复初始态

## 输出模板

```json
{
  "skill": "db-dm-materialized-view",
  "instance": "<instance_host>:<instance_port>",
  "action": "create_materialized_view",
  "status": "ok",
  "result": {
    "mview_name": "<schema>.<mview_name>",
    "build": "IMMEDIATE",
    "refresh_method": "COMPLETE",
    "query_rewrite": "ENABLED",
    "rollback_sql": "DROP MATERIALIZED VIEW <schema>.<mview_name>;"
  }
}
```
