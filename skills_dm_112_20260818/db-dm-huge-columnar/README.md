# db-dm-huge-columnar

## 能力简介
达梦 HUGE 列存表管理技能。核心能力：CREATE HUGE TABLE 创建列式存储表、列存与普通行存选型对比、分区列存表设计（范围/列表）、轻量建表与可回滚（DROP TABLE）。适用场景：OLAP 大宽表、报表与统计分析型高压缩存储、历史冷数据归档、海量明细查询。禁用场景：高频单行 UPDATE/DELETE 场景、联机交易(OLTP)热表、对列存表做强一致点更新、DROP/TRUNCATE 业务表、赋予 SYSDBA 等高危权限。

## 适用场景
- 报表、统计分析型大宽表（上百列、亿级行）
- 需要高压缩比、低存储成本的历史明细存储
- 冷数据归档（热行存 + 冷 HUGE 列存分层）
- 以列投影、聚合为主的只读分析负载

## 触发话术
- 「帮我用 db-dm-huge-columnar 在达梦上建一张 HUGE 列存表做报表分析」
- 「达梦里这张宽表适合用行存还是 HUGE 列存？帮我评估」
- 「db-dm-huge-columnar：为历史冷数据设计一张分区列存归档表」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-huge-columnar",
  "instance": "<instance_host>:<instance_port>",
  "action": "create_huge_table",
  "status": "ok",
  "result": {
    "table_name": "<schema>.<huge_table_name>",
    "storage": "SECTION=1048576, FILESIZE=104857600, COMPRESS",
    "partitioned": true,
    "partition_key": "sale_date",
    "rollback_sql": "DROP TABLE <schema>.<huge_table_name>;"
  }
}
```

## 安全边界
安全等级 modify，仅 CREATE HUGE TABLE 等轻量结构创建；禁止 DROP/TRUNCATE 业务表、禁止修改业务数据、禁止授予 SYSDBA/DBA 等高危权限；任何变更均提供可回滚 DROP TABLE 方案。

## 禁用场景
高频单行 UPDATE/DELETE 场景、联机交易 OLTP 热表、对列存表做强一致点更新、DROP/TRUNCATE 业务表、赋予 SYSDBA 等高危权限。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
