---
name: "db-kingbase-topology-best-practice"
description: "KingbaseES 高可用集群拓扑最佳实践建议技能。围绕仲裁节点（witness）、节点奇偶与反亲和、VIP/负载均衡、网络分区与脑裂防护、监控/备份节点部署位置，给出拓扑布局与避坑建议。适用场景：集群物理/逻辑拓扑规划评审、机房/可用区部署设计、反亲和与脑裂风险审查。禁用场景：不执行集群搭建与配置变更、不修改 repmgr/etcd 配置、不启停节点、不调整网络"
version: "v1.0.0"
tags:
  - "db-query"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
  - name: cluster_size
    type: int
    description: "集群节点数"
    required: false
  - name: deploy_mode
    type: string
    description: "部署模式 同城/异地/多活"
    required: false
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# KingbaseES 集群拓扑最佳实践

## 一、拓扑设计原则

- 奇数节点避免平票（2 节点裸部署会脑裂，须加 witness 或第三方仲裁）；
- 反亲和部署：节点跨机架/可用区，避免共电源/共交换机失效；
- 仲裁节点独立：witness / etcd 不与数据节点混部署；
- 监控与备份节点独立于被保护集群故障域。

## 二、仲裁与脑裂防护

```sql
-- repmgr 方案：通过 witness 节点提供仲裁票数
-- repmgr.conf 中指定 witness 节点，注册：
--   repmgr -f repmgr.conf witness create
-- 查看集群成员与角色：
--   repmgr -f repmgr.conf cluster show

-- Patroni 兼容方案：依赖 etcd/Consul（奇数成员）强一致仲裁
-- 脑裂防护由 DCS 租约保证，优于单纯 witness
```

> 与 PostgreSQL 差异：Kingbase 原生支持 repmgr 与 Patroni 兼容方案，仲裁机制与 PG 生态一致；关键在于奇数仲裁成员与独立部署。

## 三、节点奇偶与分布

| 集群规模 | 建议 | 说明 |
|---------|------|------|
| 2 节点 | 加 witness → 3 票 | 避免平票 |
| 3 节点 | 1 主 2 备 | 同城最小 HA |
| 5 节点 | 两地三中心 | 异地容灾 |
| 跨中心 | 仲裁独立 + 租约 | 防双主 |

## 四、VIP/负载均衡

- 应用通过 VIP 或 HAProxy/连接池接入，避免硬编码主库 IP；
- 读写分离：写走主库 VIP，读按权重分发到备库（结合 replica-delay-check 评估延迟）；
- 切换时 VIP 漂移 + 应用重连重试。

## 五、网络分区与双主风险

- 同城双中心需仲裁/租约机制，网络孤岛时仅持有仲裁的一侧可升主；
- 避免"双中心各半"的无仲裁拓扑（会脑裂）；
- KFS/双轨并行场景需明确回切与一致性校验流程。

## 六、监控/备份节点位置

- 监控节点（如 KCM/监控库）独立部署，不被集群故障连带；
- 备份节点（sys_rman 仓库）跨故障域，确保主集群失效仍可恢复；
- 日志与备份介质与生产数据分离。

## 七、典型最佳实践拓扑

```
推荐-同城三节点：
  [主] -- [备1] -- [备2]
          \         /
           [witness]
  应用 → VIP → 主；读 → 备1/备2

推荐-两地三中心（5 节点）：
  中心A：主 + 备
  中心B：备 + 备
  仲裁：独立 witness/etcd（第三地）
```

## 八、与 ha-topology-select 的差异

- ha-topology-select 负责"选哪种拓扑方案"（主备/repmgr/共享存储等）；
- 本技能在方案选定后，给出**拓扑布局 hygiene 建议**（仲裁、反亲和、VIP、网络分区），避免部署踩坑。
