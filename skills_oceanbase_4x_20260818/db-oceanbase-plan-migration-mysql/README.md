# OceanBase MySQL 租户迁移方案 说明文档

## 能力简介
本技能为只读评估与方案设计技能，基于源端 MySQL 和目标端 OceanBase MySQL 租户进行迁移兼容性评估、方案规划与风险分析，产出结构化迁移方案（不执行任何实际迁移操作）。仅适用于 MySQL 租户模式。

## 适用场景
- MySQL（RDS/自建/云上）迁移至 OceanBase MySQL 租户的前期评估与方案设计
- 迁移可行性分析（兼容性、性能、成本）
- 迁移步骤与时间窗口规划
- 迁移风险评估与应对策略制定
- 迁移工具选型（OMS / OBLoader / DTS）

## 触发话术
- "帮我评估一下 MySQL 迁移到 OceanBase MySQL 租户的兼容性"
- "设计一个从 MySQL 迁移到 OceanBase 的方案"
- "分析一下我的 MySQL 数据库迁移到 OceanBase 有哪些风险"
- "帮我规划一下 MySQL 迁移 OceanBase 的步骤和时间窗口"
- "MySQL 迁移 OceanBase 需要做哪些准备"
- "评估一下源端 MySQL 哪些对象不兼容 OceanBase"
- "OceanBase MySQL 迁移方案"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| source_host | string | 是 | | 源端 MySQL 实例地址（host:port） |
| target_host | string | 是 | | 目标 OceanBase 实例地址（host:port） |
| source_db_name | string | 否 | | 源端数据库名（可选，不填则评估所有业务库） |
| target_tenant_name | string | 否 | | 目标 OceanBase MySQL 租户名（可选） |
| migration_tool | string | 否 | oms | 迁移工具选择：oms / obloader / dts |
| assessment_depth | string | 否 | full | 评估深度：quick（快速评估）/ full（完整评估，含对象级兼容性） |

## 输出示例

```
# OceanBase MySQL 租户迁移方案

## 1. 迁移概述
- 源端：Aliyun RDS MySQL 8.0.28 | rm-xxx.mysql.xxx.rds.aliyuncs.com:3306
- 目标端：OceanBase 4.3.2 MySQL 租户 ob_mysql_tenant
- 数据库：3 个库，48 张表
- 数据量：256.32 GB，1.2 亿行
- 迁移工具：OMS
- 预计迁移窗口：全量 4 小时 + 增量同步 2 小时 + 切换 30 分钟

## 2. 源端信息汇总
| 项目 | 数值 |
|------|------|
| 数据库数 | 3 |
| 表数量 | 48 |
| 总数据量 | 256.32 GB |
| 总行数 | 120,000,000 |
| 视图数 | 5 |
| 存储过程数 | 12 |
| 函数数 | 3 |
| 触发器数 | 2 |
| 事件数 | 0 |
| 外键数 | 8 |
| 无主键表数 | 2 |
| 分区表数 | 4 |

## 3. 兼容性评估结果
| 检查项 | 状态 | 风险等级 | 说明 |
|--------|------|---------|------|
| 数据类型兼容性 | ok | low | 所有数据类型均兼容，无 GEOMETRY 类型 |
| SQL 语法兼容性 | ok | low | 无特殊语法差异 |
| 视图兼容性 | warning | medium | 2 个视图使用了 MySQL 特有函数，需改写 |
| 存储过程兼容性 | warning | medium | 3 个存储过程使用了动态 SQL，需验证 |
| 触发器兼容性 | ok | low | 触发器语法兼容 |
| 字符集兼容性 | ok | low | 全部使用 utf8mb4 |

不兼容项清单：
1. 视图 v_order_summary — 使用了 GROUP_CONCAT 在子查询中，需改写
2. 无主键表 tmp_log_2023 — 建议添加自增主键
3. 无主键表 config_cache — 建议添加唯一键 (config_key)

## 4. 目标端资源配置
- CPU：16 核
- 内存：48 GB
- 磁盘：900 GB
- 租户规格：unit_num=3, CPU=16C, MEM=48G
- 副本数：3

## 5. 迁移步骤
阶段1: 迁移前准备（1 天）
  ├── 源端 2 张无主键表添加主键
  ├── 2 个视图改写
  └── 目标端租户创建

阶段2: 结构迁移（OMS 自动）
  └── 48 张表结构迁移完成

阶段3: 全量数据迁移（4 小时）
  ├── 大表 orders (80GB) 按主键范围 8 通道并行
  └── 其余表 4 通道并行

阶段4: 增量同步（持续 2 小时）
  └── 增量延迟 < 3s

阶段5: 切换（30 分钟）
  ├── 源端停写 → 增量归零 → 最终校验 → 切换

## 6. 风险与应对
| 风险项 | 等级 | 应对措施 |
|--------|------|---------|
| 无主键表 | high | 已添加主键，迁移前验证 |
| 2 个视图需改写 | medium | 已完成改写脚本 |
| 大表 orders 迁移耗时 | medium | 8 通道并行，限速 50MB/s |
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与方案设计。
- 不执行任何 DDL/DML、不启动迁移任务、不创建目标对象，全程可追溯、无高危。

## 功能限制
- 不执行实际数据迁移操作（不启动 OMS 任务、不执行 mysqldump/obloader）
- 不创建目标端数据库对象（不执行 CREATE TABLE / CREATE INDEX 等 DDL）
- 不修改源端或目标端配置
- 不执行数据校验（不进行数据比对）
- 不调用其它 Skill、不自动执行
- 仅适用于 MySQL → OceanBase MySQL 租户迁移场景，Oracle 租户请使用 `db-oceanbase-plan-migration-oracle`

## 版本兼容性
- 支持源端 MySQL 5.7 / 8.0 迁移至 OceanBase 4.x MySQL 租户
- 目标端 OceanBase 4.x MySQL 模式
- 视图前缀：`oceanbase.GV$OB_*` / `oceanbase.DBA_OB_*`
- 源端通过 `INFORMATION_SCHEMA` 采集信息
- MySQL 5.6 及以下版本部分 INFORMATION_SCHEMA 表结构有差异，建议升级至 5.7+

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x MySQL 租户，支持 MySQL → OceanBase 迁移评估与方案设计。