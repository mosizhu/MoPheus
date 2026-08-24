---
name: "db-mysql-cloud-db-select"
description: "MySQL云数据库架构选型对比技能（只读顾问）。核心能力：对比自建MySQL、云托管RDS、云原生PolarDB/TDSQL、分布式TiDB/Aurora等在容量、弹性、高可用、成本(TCO)、运维负担与适用场景的差异，输出选型建议。适用场景：新业务上云选型、自建转托管评估、分布式改造选型、成本优化评估时触发。禁用场景：不部署或开通任何云实例、不做账户与资源变更、不承诺厂商具体SLA数值；仅产出选型对比与TCO建议，具体集群搭建归db-mysql-deploy-plan，数据迁移归db-mysql-data-migrate-plan。"
version: "v1.0.0"
tags: "db-ops"
params:
  - name: "workload_type"
    type: "string"
    required: true
    default: ""
    desc: "业务负载类型(如OLTP高并发、大容量归档、分析型混合、单机小库)"
  - name: "data_scale"
    type: "string"
    required: true
    default: ""
    desc: "数据规模与增长(如当前200GB、年增100GB、或超TB需分布式)"
  - name: "ha_requirement"
    type: "string"
    required: false
    default: ""
    desc: "高可用/容灾要求(如99.95%/99.99%、跨可用区、多地)"
  - name: "ops_capacity"
    type: "string"
    required: false
    default: ""
    desc: "团队自运维能力(强/中/弱)，影响自建vs托管取舍"
  - name: "cost_budget"
    type: "string"
    required: false
    default: ""
    desc: "预算敏感度(高/中/低)，用于TCO对比权重"
support_db: "mysql"
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 云数据库架构选型对比

本技能对比自建 MySQL、云托管 RDS、云原生 PolarDB/TDSQL、分布式 TiDB/Aurora 等形态在容量、弹性、高可用、成本（TCO）、运维负担与适用场景上的差异，输出选型建议。轻量化、通用化、不依赖其他 Skill，不部署或开通任何资源。

## 核心能力
- 按负载类型 / 数据规模 / 高可用要求 / 运维能力 / 预算，对比主流 MySQL 形态
- 输出选型建议与 TCO 维度权衡

## 适用场景
- 新业务上云选型、自建转托管评估
- 分布式改造选型、成本优化评估

## 禁用场景 / 安全边界
- 不部署或开通任何云实例、不做账户与资源变更
- 不承诺厂商具体 SLA 数值（仅给通用区间参考）
- 不调用其他 Skill，低耦合、自包含；仅按需手动触发，仅产出选型对比与 TCO 建议

## 执行逻辑（轻量化步骤）
1. 解析输入：负载类型 / 数据规模 / 高可用 / 运维能力 / 预算
2. 套用对比矩阵（见下方）
3. 输出推荐形态 + TCO 权衡 + 适用边界 + 风险注意

## 形态对比矩阵（只读参考）

| 维度 | 自建MySQL | 云托管RDS | 云原生PolarDB/TDSQL | 分布式TiDB |
|------|----------|----------|---------------------|-----------|
| 容量上限 | 单机/主从 | 单机规格上限 | 计算存储分离,弹性 | 近乎水平无限 |
| 弹性 | 低(人工) | 中(升降配) | 高(存储自动) | 高(扩节点) |
| 高可用 | 自运维MGR/MHA | 厂商托管 | 厂商托管多AZ | 内置多副本 |
| 运维负担 | 高 | 低 | 低 | 中 |
| 适用 | 强运维/定制 | 通用OLTP | 高弹性OLTP | 超大规模/HTAP |

## 选型建议（输出项）
- 单机小库 / 弱运维 → 云托管 RDS（低成本、免运维）
- 通用 OLTP、需弹性 → 云原生 PolarDB/TDSQL（计算存储分离）
- 超 TB、需水平扩展 / HTAP → 分布式 TiDB（评估兼容性与改造成本）
- 强定制 / 强运维 / 成本极致 → 自建 MySQL（MGR + 中间件，见 arch-design-advisor）

## 输出格式
```
=== MySQL 云数据库选型 ===
场景: OLTP高并发, 数据200GB年增100GB, 高可用99.99%, 运维中, 预算中
推荐: 云原生PolarDB(计算存储分离,弹性)
TCO权衡: 托管降运维,弹性扩容优于自建
边界: 超TB或HTAP再评估TiDB
替代: 弱运维选RDS, 强定制选自建
```

## 异常处理
- workload_type / data_scale 缺失时提示补充
- 涉及强定制或跨境合规场景提示转架构师评审
