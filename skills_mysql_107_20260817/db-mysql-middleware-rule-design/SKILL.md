---
name: "db-mysql-middleware-rule-design"
description: "MySQL中间件路由/分片规则配置方案设计技能（只读方案）。核心能力：针对已选定的中间件(ProxySQL/ShardingSphere/MyCat)，设计读写分离路由规则、分片键与分片算法、权重与故障转移策略，输出可落地的配置模板与SQL路由示例。适用场景：ProxySQL读写分离规则设计、ShardingSphere分库分表分片规则设计、MyCat分片配置规划时触发。禁用场景：不部署或热加载任何中间件配置、不在生产执行路由变更、不修改后端数据库结构；仅产出规则配置模板与路由示例，中间件选型归db-mysql-middleware-select，后端分库分表设计归db-mysql-sharding-design。"
version: "v1.0.0"
tags: "db-ops"
params:
  - name: "middleware_type"
    type: "string"
    required: true
    default: ""
    desc: "中间件类型(ProxySQL/ShardingSphere/MyCat)"
  - name: "use_case"
    type: "string"
    required: true
    default: ""
    desc: "使用场景(读写分离/分库分表/两者)，决定规则类型"
  - name: "shard_key"
    type: "string"
    required: false
    default: ""
    desc: "分片键(如user_id/order_id)与分片算法需求(取模/范围/哈希)，分表场景必填"
  - name: "rw_split_rule"
    type: "string"
    required: false
    default: ""
    desc: "读写分离规则描述(如读流量比例、强制主库查询、延迟阈值)"
  - name: "backend_topology"
    type: "string"
    required: false
    default: ""
    desc: "后端实例拓扑(如1主2从hostgroup、分片节点清单)"
support_db: "mysql"
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 中间件路由 / 分片规则配置方案设计

本技能针对已选定的中间件（ProxySQL / ShardingSphere / MyCat），设计读写分离路由规则、分片键与分片算法、权重与故障转移策略，输出可落地的配置模板与 SQL 路由示例。轻量化、通用化、不依赖其他 Skill，不部署或热加载任何配置。

## 核心能力
- 按中间件类型与使用场景，设计读写分离路由规则或分库分表分片规则
- 输出配置模板（mysql_query_rules / sharding-algorithms / schema.xml）与 SQL 路由示例

## 适用场景
- ProxySQL 读写分离规则设计
- ShardingSphere 分库分表分片规则设计
- MyCat 分片配置规划

## 禁用场景 / 安全边界
- 不部署或热加载任何中间件配置、不在生产执行路由变更
- 不修改后端数据库结构（分片键设计归 db-mysql-sharding-design）
- 不调用其他 Skill，低耦合、自包含；仅按需手动触发，仅产出规则配置模板与路由示例

## 执行逻辑（轻量化步骤）
1. 解析输入：中间件类型 / 场景 / 分片键 / 读写规则 / 后端拓扑
2. 套用规则模板（见下方）
3. 输出配置模板 + SQL 路由示例 + 风险注意

## 规则模板（只读参考）

### ProxySQL 读写分离（mysql_query_rules 模板）
```sql
-- 仅输出配置模板，不执行
INSERT INTO mysql_query_rules (rule_id, active, match_digest, destination_hostgroup, apply)
VALUES (1, 1, '^SELECT.*FOR UPDATE', 10, 1),   -- 强制主库
       (2, 1, '^SELECT', 20, 1);               -- 读流量到从库组
-- 主库组=10, 从库组=20; 权重与延迟阈值在 mysql_servers/mysql_replication_hostgroups 配置
```

### ShardingSphere 分片（sharding-algorithms 模板）
```yaml
# 仅输出配置模板，不执行
rules:
  - !SHARDING
    tables:
      t_order:
        actualDataNodes: ds${0..1}.t_order_${0..15}
        databaseStrategy:
          standard:
            shardingColumn: order_id
            shardingAlgorithmName: alg-mod
    shardingAlgorithms:
      alg-mod:
        type: INLINE
        props:
          algorithm-expression: t_order_${order_id % 16}
```

### MyCat 分片（schema.xml 模板要点）
```xml
<!-- 仅输出配置模板，不执行 -->
<table name="t_order" dataNode="dn0,dn1" rule="mod-long" />
<!-- 分片算法 mod-long: 按分片键取模路由到 dataNode -->
```

## 输出格式
```
=== MySQL 中间件规则设计 ===
中间件: ProxySQL, 场景: 读写分离
后端: 1主2从(hostgroup 10/20)
规则: SELECT FOR UPDATE→主库; 普通SELECT→从库(权重2:1)
延迟阈值: 从库Seconds_Behind>30s降级主库
风险: 事务内读走从库需显式路由,见rw-splitting
```

## 异常处理
- middleware_type / use_case 缺失时提示补充
- 分表场景未提供 shard_key 时提示必填
- 超大规模或强云原生场景提示转架构师评审
