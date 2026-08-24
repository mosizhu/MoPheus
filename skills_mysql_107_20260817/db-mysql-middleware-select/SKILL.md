---
name: "db-mysql-middleware-select"
description: "MySQL数据库中间件选型顾问技能。核心能力：针对分片、读写分离、高可用等场景，对比ProxySQL、MyCat、ShardingSphere、Vitess的能力边界、适用规模与运维成本，输出选型建议。适用场景：需要引入数据库中间件、在多种中间件间做选型决策、评估分片/读写分离方案时触发。禁用场景：本技能为只读顾问，不部署或配置任何中间件、不执行数据分片与路由变更，仅产出选型对比与建议。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "scenario_desc"
    type: "string"
    required: true
    default: ""
    desc: "中间件需求场景描述（如仅需读写分离、需要分片、规模、是否云原生、团队运维能力）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 数据库中间件选型顾问

本技能针对分片、读写分离、高可用等场景，对比 ProxySQL、MyCat、ShardingSphere、Vitess 的能力边界、适用规模与运维成本，输出选型建议。轻量化、通用化、不依赖其他 Skill，不部署或配置任何中间件。

## 核心能力
- 对比 ProxySQL / MyCat / ShardingSphere / Vitess 的分片、读写分离、高可用能力
- 输出中间件选型建议与适用边界

## 适用场景
- 需要引入数据库中间件
- 在多种中间件间做选型决策
- 评估分片 / 读写分离方案

## 禁用场景 / 安全边界
- 不部署或配置任何中间件、不执行数据分片与路由变更
- 不调用其他 Skill，低耦合、自包含
- 仅按需手动触发，仅产出选型对比与建议

## 执行逻辑（轻量化步骤）
1. 解析 scenario_desc：是否分片、读写分离、规模、云原生、运维能力
2. 套用对比矩阵（见下方）
3. 输出推荐中间件 + 适用边界 + 风险注意

## 中间件对比矩阵（只读参考）

| 维度 | ProxySQL | MyCat | ShardingSphere | Vitess |
|------|----------|-------|----------------|--------|
| 读写分离 | 强 | 支持 | 强 | 支持 |
| 分片 | 弱（规则路由） | 支持 | 强（弹性/加密） | 强（集群分片） |
| 高可用 | 配合MGR/MHA | 配合 | 配合 | 内置集群(基于MySQL) |
| 云原生 | 一般 | 一般 | 支持(Proxy/JDBC) | 原生(K8s) |
| 运维成本 | 低 | 中 | 中 | 高 |
| 适用 | 轻量读写分离 | 传统分片 | 分片+读写一体 | 超大规模/云原生 |

## 选型建议（输出项）
- 仅需读写分离/读扩展 → ProxySQL（轻量、低运维）
- 需分片 + 读写分离一体 → ShardingSphere
- 传统分库分表 → MyCat / ShardingSphere
- 超大规模 / K8s 云原生 → Vitess

## 输出格式
```
=== MySQL 中间件选型 ===
场景: 需要分片+读写分离, 中等规模, 非云原生
推荐: ShardingSphere
理由: 分片与读写一体, 运维中
边界: 需应用侧接入(Proxy/JDBC)
替代: 仅读写分离选ProxySQL
```

## 异常处理
- scenario_desc 过简时提示补充分片需求/规模/运维能力
- 超大规模或强云原生场景提示转架构师评审
