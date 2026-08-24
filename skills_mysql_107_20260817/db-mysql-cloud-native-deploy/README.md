# MySQL 云原生部署方案设计 说明文档

## 能力简介
只读方案设计，覆盖 Kubernetes Operator、StatefulSet、容器化最佳实践、Sidecar 监控、云原生备份恢复、多机房容灾拓扑。

## 适用场景
- MySQL 容器化部署规划
- K8s 上的 InnoDB Cluster 部署
- 云迁移方案设计
- 云原生高可用架构规划
- 容器化 MySQL 监控方案

## 触发话术
- "设计一套 K8s 上的 MySQL 高可用部署方案"
- "MySQL 容器化怎么做"
- "云原生备份恢复方案"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| deploy_target | string | 是 | | 部署目标：k8s/cloud_aws/cloud_aliyun/cloud_huawei/hybrid |
| cluster_type | string | 否 | innodb_cluster | 集群类型：innodb_cluster/mgr/master_slave/single |
| ha_requirement | string | 否 | 99.95% | 高可用要求（如 99.95%/99.99%） |

## 输出示例
```
=== 部署方案选型 ===
MySQL Operator    K8s原生InnoDB Cluster   MGR自动故障转移   中
Percona Operator  PXC集群+HAProxy          Galera强一致      中
StatefulSet      自定义容器化部署          需自行实现        高
云托管RDS        无需运维                  云厂商保障        低
```

## 安全边界
- 本技能安全等级为 query，仅产出部署方案与配置清单
- 不实际部署 K8s 资源、不修改现有实例配置
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不实际部署 K8s 资源
- 不修改现有实例配置
- 不涉及具体云厂商 API 调用
- 不调用其他 Skill

## 版本记录
- 2026-08-17 整改：README 由非标模块重构为标准 8 模块；description 禁用场景归一为禁用场景；author 归一为出厂预置。
- 2026-08-15 初版。
