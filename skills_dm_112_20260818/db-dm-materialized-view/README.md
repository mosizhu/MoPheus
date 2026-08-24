# db-dm-materialized-view

## 能力简介
达梦物化视图管理技能。核心能力：CREATE MATERIALIZED VIEW 创建物化视图、REFRESH COMPLETE/FAST 刷新、查询重写(QUERY REWRITE)评估、轻量建/刷新(可回滚 DROP MATERIALIZED VIEW)。适用场景：报表预聚合加速、跨表汇总查询优化、只读分析场景。禁用场景：不修改基表数据、不在业务高峰刷新大表视图、不创建物化视图日志以外的基表结构变更、不赋予 SYSDBA 等高危权限。

## 适用场景
- 报表/看板预聚合加速
- 跨多表汇总查询的性能优化
- 只读分析库、数据集市的派生表
- 降低重复大聚合的代价

## 触发话术
- 「用 db-dm-materialized-view 给这张汇总查询建个物化视图加速」
- 「达梦里怎么建物化视图并定时刷新？帮我出方案」
- 「db-dm-materialized-view：评估这张报表是否适合查询重写」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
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

## 安全边界
安全等级 modify，仅 CREATE MATERIALIZED VIEW / REFRESH 等轻量变更；禁止修改基表业务数据、禁止基表 DDL（除非明确授权评估）、禁止授予 SYSDBA/DBA 等高危权限；任何变更均提供可回滚 DROP MATERIALIZED VIEW 方案。

## 禁用场景
不修改基表数据、不在业务高峰刷新大表视图、不创建物化视图日志以外的基表结构变更、不赋予 SYSDBA 等高危权限。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
