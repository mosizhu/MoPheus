# db-dm-sharding-migration

## 能力简介
达梦单节点到MPP集群迁移方案设计技能（只读方案）。核心能力：设计从单节点到达梦MPP分布式集群的分批迁移方案，覆盖全量数据导出导入、增量同步、双写过渡、灰度切换、数据校验与回滚预案。适用场景：已完成MPP分片设计、需将存量单节点数据平滑迁移到MPP集群、灰度割接规划。禁用场景：仅产出迁移方案与步骤草案，不连接数据库执行任何数据搬迁/同步/双写配置。

## 适用场景
已完成MPP分片设计、需将存量单节点数据平滑迁移到MPP集群、灰度割接规划。

## 触发话术
- 「请对达梦实例执行达梦单节点到MPP集群迁移方案设计技能（只读方案）。核心能力」
- 「帮我做达梦单节点到MPP集群迁移方案设计技能（只读方案）。核心能力，实例地址 host:port」
- 「db-dm-sharding-migration：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| src_instance | string | 是 |  | 源单节点实例地址（host:port） |
| dst_instance | string | 是 |  | 目标MPP集群入口地址（host:port） |
| table_name | string | 是 |  | 待迁移的表名（可含schema） |

## 输出示例
```json
{
  "skill": "db-dm-sharding-migration",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
仅产出迁移方案与步骤草案，不连接数据库执行任何数据搬迁/同步/双写配置。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
