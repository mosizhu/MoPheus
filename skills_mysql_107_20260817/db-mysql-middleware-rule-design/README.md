# MySQL 中间件路由 / 分片规则配置方案设计 说明文档

## 能力简介
针对已选定的中间件（ProxySQL / ShardingSphere / MyCat），设计读写分离路由规则、分片键与分片算法、权重与故障转移策略，输出可落地的配置模板（mysql_query_rules / sharding-algorithms / schema.xml）与 SQL 路由示例，作为中间件选型后的下一步落地设计。

## 适用场景
- ProxySQL 读写分离规则（mysql_query_rules）设计
- ShardingSphere 分库分表分片规则（sharding-algorithms）设计
- MyCat 分片配置（schema.xml）规划

## 触发话术
- "ProxySQL 的读写分离规则怎么配"
- "ShardingSphere 按 order_id 分片，分片算法怎么写"
- "MyCat 分库分表的分片规则帮我设计一下"
- "中间件选好了，路由规则模板给我一份"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| middleware_type | string | 是 | | 中间件类型(ProxySQL/ShardingSphere/MyCat) |
| use_case | string | 是 | | 使用场景(读写分离/分库分表/两者)，决定规则类型 |
| shard_key | string | 否 | | 分片键(如user_id/order_id)与分片算法需求(取模/范围/哈希)，分表场景必填 |
| rw_split_rule | string | 否 | | 读写分离规则描述(如读流量比例、强制主库查询、延迟阈值) |
| backend_topology | string | 否 | | 后端实例拓扑(如1主2从hostgroup、分片节点清单) |

## 输出示例
```
=== MySQL 中间件规则设计 ===
中间件: ProxySQL, 场景: 读写分离
后端: 1主2从(hostgroup 10/20)
规则: SELECT FOR UPDATE→主库; 普通SELECT→从库(权重2:1)
延迟阈值: 从库Seconds_Behind>30s降级主库
风险: 事务内读走从库需显式路由,见rw-splitting
```

## 安全边界
- 本技能安全等级为 query，仅执行只读规则设计与模板输出，不执行任何配置变更
- 不涉及中间件部署、配置热加载、后端数据库结构修改等任何写操作
- 仅输出规则配置模板与 SQL 路由示例；单次生成耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不部署或热加载任何中间件配置（ProxySQL / ShardingSphere / MyCat）
- 不在生产执行路由变更、读写切换等运行时操作
- 不修改后端数据库结构（分片键与表设计移交 db-mysql-sharding-design）
- 不做中间件选型决策（移交 db-mysql-middleware-select）

## 版本记录
- 2026-08-17 初版：围绕中间件路由/分片规则配置方案设计，补全 9 字段 YAML 元信息与 README 8 模块；明确禁用场景与相邻技能边界。
