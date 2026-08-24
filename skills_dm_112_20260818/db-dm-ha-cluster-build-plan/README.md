# db-dm-ha-cluster-build-plan

## 能力简介
达梦数据守护集群部署方案技能（只读方案）。核心能力：生成主备/Watcher架构部署方案、dmmal.ini/dmwatcher.ini/dmmonitor.ini完整配置、MAL链路规划、同步模式选型（SYNC/ASYNC/TIMELY）、主备初始化步骤。适用场景：数据守护集群搭建规划、主备环境初始化、容灾环境建设、同步模式选型。禁用场景：不实际搭建数据守护、不修改实例配置、不启动守护进程、仅产出方案与步骤。

## 适用场景
数据守护集群搭建规划、主备环境初始化、容灾环境建设、同步模式选型。

## 触发话术
- 「请对达梦实例执行达梦数据守护集群部署方案技能（只读方案）。核心能力：生成主备」
- 「帮我做达梦数据守护集群部署方案技能（只读方案）。核心能力：生成主备，实例地址 host:port」
- 「db-dm-ha-cluster-build-plan：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库主库实例地址（host:port） |
| cluster_type | string | 否 |  | 集群类型（primary_standby/primary_primary），可选 |

## 输出示例
```json
{
  "skill": "db-dm-ha-cluster-build-plan",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不实际搭建数据守护、不修改实例配置、不启动守护进程、仅产出方案与步骤。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
