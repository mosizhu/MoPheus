# db-dm-stats-refresh

## 能力简介
达梦统计信息刷新与直方图维护技能。核心能力：执行DBMS_STATS.GATHER_TABLE_STATS/GATHER_SCHEMA_STATS、SP_ANALYZE_TABLE刷新表统计信息，创建/删除列直方图。适用场景：优化器因统计信息过期导致选错执行计划时刷新、为倾斜列建立直方图。禁用场景：不修改表结构、不修改数据、非破坏性可回滚。

## 适用场景
优化器因统计信息过期导致选错执行计划时刷新、为倾斜列建立直方图。

## 触发话术
- 「请对达梦实例执行达梦统计信息刷新与直方图维护技能。核心能力：执行DBMS_S」
- 「帮我做达梦统计信息刷新与直方图维护技能。核心能力：执行DBMS_S，实例地址 host:port」
- 「db-dm-stats-refresh：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-stats-refresh",
  "instance": "<instance_host>:<instance_port>",
  "action": "<操作描述>",
  "affected": "<影响对象>",
  "rollback": "<回滚方式>",
  "status": "success"
}
```

## 安全边界
可控轻量变更（modify）：仅开放低风险常规运维操作，必须二次确认、可回滚、全程留痕；严禁破坏性高危操作。

## 禁用场景
不修改表结构、不修改数据、非破坏性可回滚。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
