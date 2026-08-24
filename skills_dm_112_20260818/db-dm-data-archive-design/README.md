# db-dm-data-archive-design

## 能力简介
达梦数据归档与冷热分离方案设计技能。核心能力：设计数据归档与冷热分离方案，覆盖归档策略（定时/触发式）、分区交换（ALTER TABLE EXCHANGE PARTITION）、压缩归档表、时序数据轮转、大表瘦身路线，评估对查询与备份的影响。适用场景：历史订单/日志等大表膨胀、查询变慢、备份窗口过长、需冷热分离。禁用场景：仅产出归档方案与操作步骤草案，不连接数据库执行DELETE/PURGE/分区交换等写操作；不删除任何业务数据。

## 适用场景
历史订单/日志等大表膨胀、查询变慢、备份窗口过长、需冷热分离。

## 触发话术
- 「请对达梦实例执行达梦数据归档与冷热分离方案设计技能。核心能力：设计数据归档与」
- 「帮我做达梦数据归档与冷热分离方案设计技能。核心能力：设计数据归档与，实例地址 host:port」
- 「db-dm-data-archive-design：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |
| table_name | string | 是 |  | 待归档的表名（可含schema） |
| archive_condition | string | 是 |  | 归档条件，如 create_time < '2024-01-01' |

## 输出示例
```json
{
  "skill": "db-dm-data-archive-design",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
仅产出归档方案与操作步骤草案，不连接数据库执行DELETE/PURGE/分区交换等写操作；不删除任何业务数据。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
