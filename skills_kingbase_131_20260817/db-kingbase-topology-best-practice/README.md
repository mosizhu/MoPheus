# db-kingbase-topology-best-practice

## 能力简介

KingbaseES 高可用集群拓扑最佳实践建议技能。围绕仲裁节点（witness）、节点奇偶与反亲和、VIP/负载均衡、网络分区与脑裂防护、监控/备份节点部署位置，给出拓扑布局与避坑建议。

## 适用场景
- 集群物理/逻辑拓扑规划评审
- 机房/可用区部署设计与反亲和审查
- 脑裂风险与网络分区防护评估

## 触发话术
- "帮我处理一下与 topology-best-practice 相关的问题"
- "评审一下 Kingbase 集群拓扑布局，给出最佳实践建议"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |
| cluster_size | int | 否 | - | 集群节点数 |
| deploy_mode | string | 否 | - | 部署模式 同城/异地/多活 |

## 输出示例

```json
{
  "skill": "db-kingbase-topology-best-practice",
  "safe": true,
  "result": "拓扑布局建议 + 仲裁/反亲和/VIP/网络分区避坑清单"
}
```

## 安全边界
- 仅输出拓扑建议与评审，不执行搭建、不修改配置、不调整网络

## 禁用场景
- 不执行集群搭建与配置变更
- 不修改 repmgr/etcd 配置
- 不启停节点
- 不调整网络

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
