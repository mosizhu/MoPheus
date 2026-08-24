---
name: "db-mysql-engine-select"
description: "MySQL存储引擎选型顾问技能。核心能力：依据负载类型（OLTP/OLAP/读多写少/高写吞吐/键值/内存型），对比InnoDB、MyRocks、MyISAM、NDB的取舍与适用边界，输出选型建议。适用场景：新建表/库选型、评估现有引擎是否匹配负载、性能优化选型评审时触发。禁用场景：本技能为只读顾问，不执行任何存储引擎转换（ALTER TABLE ... ENGINE）、不修改表结构，仅产出选型建议与影响说明。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "workload_type"
    type: "string"
    required: true
    default: ""
    desc: "负载类型描述（如OLTP事务型/OLAP分析型/读多写少/高写吞吐/键值/内存型/需要集群）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 存储引擎选型顾问

本技能依据负载类型，对比 InnoDB、MyRocks、MyISAM、NDB 的取舍与适用边界，输出选型建议。轻量化、通用化、不依赖其他 Skill，不执行任何存储引擎转换。

## 核心能力
- 按负载类型对比 InnoDB / MyRocks / MyISAM / NDB 的取舍
- 输出存储引擎选型建议与影响说明

## 适用场景
- 新建表 / 库选型
- 评估现有引擎是否匹配负载
- 性能优化选型评审

## 禁用场景 / 安全边界
- 不执行任何存储引擎转换（ALTER TABLE ... ENGINE）、不修改表结构
- 不调用其他 Skill，低耦合、自包含
- 仅按需手动触发，仅产出选型建议与影响说明

## 执行逻辑（轻量化步骤）
1. 解析 workload_type：事务型/分析型/读多写少/高写/键值/集群
2. 套用引擎对比矩阵（见下方）
3. 输出推荐引擎 + 适用边界 + 迁移影响

## 存储引擎对比矩阵（只读参考）

| 引擎 | 事务 | 锁粒度 | 压缩 | 适用负载 | 注意 |
|------|------|-------|------|---------|------|
| InnoDB | 支持 | 行级 | 一般 | 通用 OLTP（默认） | 绝大多数场景首选 |
| MyRocks | 支持 | 行级 | 高压缩 | 高写吞吐/存储成本敏感 | 读性能弱于InnoDB，生态限制 |
| MyISAM | 不支持 | 表级 | 支持 | 只读/全文(旧) | 无事务、崩溃易损，不推荐新业务 |
| NDB | 支持 | 行级 | 不支持 | 内存型/高可用集群 | 部署复杂，需专用集群 |

## 选型建议（输出项）
- 通用 OLTP → InnoDB（默认）
- 高写吞吐 + 存储成本敏感 → MyRocks（评估读性能）
- 历史只读/分析（旧系统）→ MyISAM（新业务不推荐）
- 内存型/需集群高可用 → NDB（专用集群）

## 输出格式
```
=== MySQL 存储引擎选型 ===
负载: 高写吞吐+存储敏感(日志类)
推荐: MyRocks
理由: 高压缩降低存储, 写吞吐优
边界: 读延迟高于InnoDB, 需验证
迁移: ALTER TABLE ... ENGINE=MyRocks(由DBA评估执行)
```

## 异常处理
- workload_type 缺失时提示补充负载特征
- 需跨引擎迁移（ALTER TABLE ENGINE）时仅给建议，不执行
