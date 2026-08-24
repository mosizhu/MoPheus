---
name: "db-kingbase-kdms-compat-check"
description: "基于 KDMS（金仓数据库迁移评估系统）的源库兼容性评估技能。指导通过 KDMS 非侵入式采集源库对象，生成《兼容性诊断报告》，解读兼容度、阻塞项与改造人天，支撑去 O/去 M 决策。适用场景：迁移项目启动前的自动化评估、KDMS 报告解读、兼容性达标判定（Go/No-Go）。禁用场景：不执行 KDMS 软件安装部署、不执行 KDTS 数据搬迁、不修改源库或目标库、不启停实例"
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
  - name: source_type
    type: string
    description: "源库类型 oracle/mysql/sqlserver/postgresql"
    required: false
  - name: kdms_report_path
    type: string
    description: "KDMS 评估报告本地路径或采集包路径"
    required: false
support_db: kingbase
safe_level: "query"
author: "出厂预置"
update_time: 2026-08-17
---

# KDMS 兼容性评估

## 一、KDMS 定位

- KDMS（Kingbase Database Migration Suite/System）：金仓官方迁移评估系统，对源库做**非侵入式**对象采集与兼容性分析；
- 自动扫描约 19 类对象（表、视图、触发器、函数、存储过程、包等），输出《兼容性诊断报告》；
- 与 KDTS（数据迁移）、KFS（双轨并行同步）构成"先评估、后迁移"的迁移闭环。

## 二、评估流程

```
1. 在 KDMS 控制台新建数据源（填写源库类型/地址/账号）
2. 选择 schema 执行采集（非侵入，不锁表）
3. 系统自动扫描并生成兼容性诊断报告
4. 下载报告，按对象类型下钻查看不兼容项
5. 评估兼容度% 与改造人天，判定 Go/No-Go
6. 将报告移交 KDTS 执行结构/数据迁移
```

## 三、报告关键指标解读

| 指标 | 含义 | 决策用途 |
|------|------|---------|
| 有效对象数 | 被扫描的对象总量 | 规模基线 |
| 直接兼容数 | 无需改造即可转换 | 自动转换占比 |
| 不兼容数 | 需人工介入 | 改造工作量 |
| 兼容度% | 直接兼容 / 有效对象 | Go/No-Go 阈值 |
| 改造人天 | 预估工时 | 排期与成本 |
| 需人工介入项 | 阻塞清单 | 风险跟踪 |

## 四、不兼容项归类与处理

| 层级 | 示例 | 处理方式 |
|------|------|---------|
| 语法层 | 函数名/分页差异 | KDMS 自动改写 |
| 语义层 | 空值/NLS 行为 | 调整兼容参数 |
| 架构层 | DBLink/外部表/特殊存储 | 人工重构 |

## 五、Go/No-Go 判定标准

- 兼容度 ≥ 99% 且无架构层阻塞：建议 Go；
- 兼容度 95%~99% 或有少量语义层改造：条件 Go（先试点）；
- 兼容度 < 95% 或存在架构层阻塞：No-Go，需专项改造或放弃自动化路径。

## 六、与 KDTS/KFS 衔接

- KDMS 评估 → KDTS 结构迁移（自动翻译 DDL）→ 离线全量 + KFS 在线增量 → 双轨并行验证 → 正式切换；
- KDMS 报告中的"不兼容对象"清单是 KDTS 迁移前必须清零的待办。

## 七、与手工评估的关系

- KDMS 自动化覆盖对象级兼容；
- db-kingbase-oracle-compat-check / db-kingbase-mysql-compat-check 做手工深度核查与参数级确认，二者互补。

## 八、说明与边界

- 本技能仅指导 KDMS 评估方法论与报告解读，**不执行** KDMS 安装、KDTS 搬迁；
- KDMS 为 Web 控制台工具，评估过程不影响源库运行（非侵入）。
