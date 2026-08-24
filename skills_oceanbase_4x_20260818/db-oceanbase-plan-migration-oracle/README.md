# OceanBase Oracle 租户迁移方案 说明文档

## 能力简介
本技能为只读评估与方案设计技能，基于源端 Oracle 和目标端 OceanBase Oracle 租户进行迁移兼容性评估、方案规划与风险分析，产出结构化迁移方案（不执行任何实际迁移操作）。仅适用于 Oracle 租户模式。

## 适用场景
- Oracle（RAC/单实例/Exadata）迁移至 OceanBase Oracle 租户的前期评估与方案设计
- 迁移可行性分析（兼容性、性能、成本）
- 迁移步骤与停机窗口规划
- 迁移风险评估与应对策略制定
- 迁移工具选型（OMS / OBLoader / DTS / OGG）
- Oracle 特有对象（包/序列/同义词/DBLink/物化视图）迁移评估

## 触发话术
- "帮我评估一下 Oracle 迁移到 OceanBase Oracle 租户的兼容性"
- "设计一个从 Oracle 迁移到 OceanBase 的方案"
- "分析一下我的 Oracle 数据库迁移到 OceanBase 有哪些风险"
- "帮我规划一下 Oracle 迁移 OceanBase 的步骤和时间窗口"
- "Oracle 迁移 OceanBase 需要做哪些准备"
- "评估一下源端 Oracle 哪些对象不兼容 OceanBase"
- "Oracle 的 PL/SQL 包迁移到 OceanBase 有哪些限制"
- "OceanBase Oracle 迁移方案"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| source_host | string | 是 | | 源端 Oracle 实例地址（host:port/service_name） |
| target_host | string | 是 | | 目标 OceanBase 实例地址（host:port） |
| source_schema | string | 否 | | 源端 Oracle Schema 名（可选，不填则评估所有业务 Schema） |
| target_tenant_name | string | 否 | | 目标 OceanBase Oracle 租户名（可选） |
| migration_tool | string | 否 | oms | 迁移工具选择：oms / obloader / dts |
| assessment_depth | string | 否 | full | 评估深度：quick（快速评估）/ full（完整评估，含 PL 对象级兼容性） |

## 输出示例

```
# OceanBase Oracle 租户迁移方案

## 1. 迁移概述
- 源端：Oracle RAC 19c | orcldb-scan.example.com:1521/ORCLPDB
- 目标端：OceanBase 4.3.2 Oracle 租户 ob_oracle_tenant
- Schema：3 个 Schema，62 张表
- 数据量：486.50 GB，2.8 亿行
- 迁移工具：OMS
- 预计迁移窗口：全量 8 小时 + 增量同步 4 小时 + 切换 1 小时

## 2. 源端信息汇总
| 项目 | 数值 |
|------|------|
| Schema 数 | 3 |
| 表数量 | 62 |
| 总数据量 | 486.50 GB |
| 总行数 | 280,000,000 |
| 视图数 | 8 |
| 物化视图数 | 2 |
| 存储过程数 | 28 |
| 函数数 | 15 |
| 包数 | 12 |
| 触发器数 | 6 |
| 序列数 | 45 |
| 同义词数 | 23 |
| DBLink 数 | 3 |
| 自定义类型数 | 5 |
| 无主键表数 | 3 |
| 分区表数 | 8 |
| LOB 表数 | 12 |

## 3. PL/SQL 对象分布
| 对象类型 | 数量 | 预计自动迁移 | 需手动改写 |
|----------|------|-------------|-----------|
| 包/包体 | 12 | 9 | 3 |
| 存储过程 | 28 | 24 | 4 |
| 函数 | 15 | 13 | 2 |
| 触发器 | 6 | 4 | 2 |
| 类型 | 5 | 2 | 3 |

## 4. 兼容性评估结果
| 检查项 | 状态 | 风险等级 | 说明 |
|--------|------|---------|------|
| 数据类型兼容性 | ok | low | 无 IOT、XMLTYPE、BFILE 等不兼容类型 |
| SQL 语法兼容性 | ok | low | 语法兼容良好 |
| PL/SQL 兼容性 | warning | medium | 3 个包依赖 UTL_HTTP 需改造 |
| 视图兼容性 | ok | low | 8 个视图基本兼容 |
| 物化视图兼容性 | warning | medium | 2 个物化视图刷新方式需调整 |
| 触发器兼容性 | warning | medium | 2 个复合触发器需改写 |
| 序列兼容性 | ok | low | 45 个序列基本兼容 |
| 同义词兼容性 | ok | low | 23 个同义词基本兼容 |
| DBLink 兼容性 | warning | medium | 3 个 DBLink 需验证目标端支持 |
| 字符集兼容性 | ok | low | 源端 AL32UTF8 |

不兼容项清单：
1. 包 PKG_HTTP_API — 依赖 UTL_HTTP，需改造为外部 HTTP 服务
2. 包 PKG_SMTP_NOTIFY — 依赖 UTL_SMTP，需改造为外部邮件服务
3. 包 PKG_AQ_PROCESSOR — 依赖高级队列（AQ），需改用消息队列中间件
4. 无主键表 LOG_ARCHIVE_2022 — 建议添加主键
5. 无主键表 TEMP_DATA_CACHE — 建议添加唯一键
6. 无主键表 SESSION_STORE — 建议添加主键
7. 物化视图 MV_MONTHLY_SUMMARY — 刷新方式需调整
8. 物化视图 MV_DAILY_REPORT — 改写为普通视图
9. 触发器 TRG_COMPOUND_AUDIT — 复合触发器需改写为多个简单触发器
10. 类型 TY_ADDRESS_LIST — 嵌套表类型，需改造为关联表
11. 类型 TY_PHONE_ARRAY — VARRAY 类型，需改造为关联表

## 5. 目标端资源配置
- CPU：32 核
- 内存：160 GB
- 磁盘：2100 GB
- 租户规格：unit_num=3, CPU=32C, MEM=160G
- 副本数：3

## 6. 迁移步骤
阶段1: 迁移前准备（5 天）
  ├── 3 张无主键表添加主键
  ├── 3 个包改写（PKG_HTTP_API / PKG_SMTP_NOTIFY / PKG_AQ_PROCESSOR）
  ├── 2 个复合触发器改写
  ├── 3 个自定义类型改造
  └── 目标端租户创建

阶段2: 结构迁移（OMS 自动）
  └── 62 张表结构迁移完成

阶段3: 全量数据迁移（8 小时）
  ├── 大表 TRANSACTIONS (180GB) 按分区 8 通道并行
  └── 其余表 4 通道并行

阶段4: PL 对象迁移（1 天）
  ├── 9 个包自动迁移成功
  ├── 3 个包手动改写后迁移
  └── PL 对象编译验证通过

阶段5: 增量同步（持续 4 小时）
  └── 增量延迟 < 5s

阶段6: 切换（1 小时）
  ├── 源端停写 → 增量归零 → 最终校验 → 序列校对 → 切换

## 7. 风险与应对
| 风险项 | 等级 | 应对措施 |
|--------|------|---------|
| AQ 高级队列 | high | 已改用 Kafka 消息队列 |
| 3 个无主键表 | high | 已添加主键，迁移前验证 |
| 3 个包需改写 | medium | 已完成改写脚本，功能测试通过 |
| 大表 TRANSACTIONS 迁移 | medium | 按分区迁移，8 通道并行 |
| 3 个 DBLink | medium | 目标端已验证，需重新创建 |
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与方案设计。
- 不执行任何 DDL/DML、不启动迁移任务、不创建目标对象，全程可追溯、无高危。

## 功能限制
- 不执行实际数据迁移操作（不启动 OMS 任务、不执行 expdp/impdp/obloader）
- 不创建目标端数据库对象（不执行 CREATE TABLE / CREATE INDEX 等 DDL）
- 不修改源端或目标端配置
- 不执行数据校验（不进行数据比对）
- 不调用其它 Skill、不自动执行
- 仅适用于 Oracle → OceanBase Oracle 租户迁移场景，MySQL 租户请使用 `db-oceanbase-plan-migration-mysql`

## 版本兼容性
- 支持源端 Oracle 11gR2 / 12c / 18c / 19c / 21c / 23ai 迁移至 OceanBase 4.x Oracle 租户
- 目标端 OceanBase 4.x Oracle 模式
- 视图前缀：`SYS.GV$OB_*` / `SYS.DBA_OB_*` / `SYS.DBA_*`
- 源端通过 `DBA_*` 视图采集信息（需 DBA 权限或 SELECT_CATALOG_ROLE）
- Oracle 11gR1 及以下版本部分 DBA 视图字段有差异，不在本技能支持范围内

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x Oracle 租户，支持 Oracle → OceanBase 迁移评估与方案设计。