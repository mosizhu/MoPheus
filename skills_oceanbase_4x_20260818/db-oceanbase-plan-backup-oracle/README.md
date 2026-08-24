# OceanBase Oracle 租户备份策略 说明文档

## 能力简介
本技能为只读查询与备份策略方案设计技能，基于 OceanBase 4.x Oracle 租户进行备份策略规划、备份目的地配置、备份调度与保留策略设计、备份状态监控与校验，产出结构化备份策略方案（不执行实际备份操作）。仅适用于 Oracle 租户模式。

## 适用场景
- OceanBase Oracle 租户备份体系建设与策略制定
- 备份策略优化（周期调整、保留策略调整、性能优化）
- 备份完整性校验与有效性验证
- 备份恢复演练方案设计
- 备份故障排查与状态诊断
- 备份介质切换（NFS → OSS / COS）
- Oracle 租户特有的备份与恢复需求评估（序列/同义词/DBLink/PL 对象）

## 触发话术
- "帮我设计一个 OceanBase Oracle 租户的备份策略"
- "OceanBase Oracle 租户备份策略怎么配置"
- "帮我检查一下 Oracle 租户的备份状态"
- "OceanBase Oracle 租户的备份目的地怎么配置"
- "帮我规划 OceanBase Oracle 租户的备份保留策略"
- "OceanBase Oracle 租户日志归档怎么开启"
- "帮我设计一个备份恢复方案"
- "OceanBase Oracle 租户备份完整性校验"
- "Oracle 租户恢复后序列怎么处理"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 OceanBase 实例地址（host:port） |
| tenant_name | string | 是 | | 目标 Oracle 租户名 |
| backup_dest_type | string | 否 | | 备份目的地类型：NFS / OSS / COS（可选，不填则查询当前配置） |
| backup_dest_path | string | 否 | | 备份目的地路径（可选，如 NFS 挂载路径 / OSS bucket / COS bucket） |
| plan_type | string | 否 | full | 方案类型：full（完整备份策略，含全量+增量+归档）/ simple（仅全量备份）/ archive_only（仅日志归档） |

## 输出示例

```
# OceanBase Oracle 租户备份策略方案

## 1. 环境概况
- 集群：obcluster_01
- 租户：ob_oracle_tenant（Oracle 模式）
- 数据量：486.50 GB，62 张表
- 日志量：25.8 GB/天
- Schema 数：3
- 评估时间：2026-08-20 10:00:00

## 2. 备份需求
| 指标 | 要求 | 说明 |
|------|------|------|
| RPO | ＜ 30 分钟 | 数据丢失容忍度 |
| RTO | ＜ 4 小时 | 恢复时间目标 |
| 备份保留期 | 14 天 | 备份可恢复窗口 |
| 备份介质 | OSS | 对象存储 |

## 3. 备份目的地配置
- 类型：OSS
- 路径：oss://ob-backup-bucket/ob_oracle_tenant?host=oss-cn-hangzhou.aliyuncs.com
- 副本数：3
- 日志归档路径：oss://ob-backup-bucket/ob_oracle_tenant_archive

## 4. 备份策略
### 全量备份
- 周期：每周日 02:00
- 时间窗口：02:00-08:00（6 小时）
- 并发度：4
- 预计耗时：约 5 小时

### 增量备份
- 周期：周一至周六 02:00
- 时间窗口：02:00-04:00（2 小时）
- 并发度：2
- 预计耗时：约 0.8 小时

### 日志归档
- 模式：持续归档
- 并发度：2
- 切分间隔：1 天

## 5. 备份保留策略
- 恢复窗口：14 天
- 自动清理：开启
- 副本数：3

## 6. Oracle 租户备份注意事项
| 项目 | 处理方式 | 说明 |
|------|---------|------|
| 序列（SEQUENCE） | 记录当前值，恢复后校对 | 避免序列值跳号 |
| 同义词（SYNONYM） | 自动备份定义 | 恢复后验证有效性 |
| DBLink | 记录列表，恢复后重建 | 外部连接不自动恢复 |
| PL/SQL 对象 | 自动备份 | 恢复后验证编译状态 |
| 物化视图 | 备份定义 | 恢复后需手动刷新 |

## 7. 备份监控
| 监控项 | 阈值 | 告警级别 |
|--------|------|---------|
| 全量备份失败 | 连续 2 次 | 严重 |
| 增量备份失败 | 连续 2 次 | 严重 |
| 日志归档延迟 | > 10 分钟 | 警告 |
| 备份空间使用率 | > 80% | 警告 |
| 最近备份超过 | 24 小时 | 警告 |

## 8. 恢复方案
- 恢复路径：全量（backup_set_20260818）→ 增量（6 个）→ 日志归档（14 个）
- 预计恢复时间：约 3 小时
- 恢复步骤：
  1. ALTER SYSTEM RESTORE ob_oracle_tenant FROM 'oss://...' UNTIL SCN = 1234567890123;
  2. ALTER SYSTEM RECOVER TENANT ob_oracle_tenant UNTIL SCN = 1234567890123;
  3. 序列值校对（ALTER SEQUENCE ... RESTART WITH ...）
  4. 同义词有效性验证
  5. DBLink 重新创建
  6. PL/SQL 对象编译状态验证
  7. 业务功能验证

## 9. 备份校验清单
- [√] 最近一次全量备份状态为 COMPLETED（RESULT=0）
- [√] 最近一次增量备份状态为 COMPLETED（RESULT=0）
- [√] 日志归档连续无中断
- [√] 备份集文件数量与预期一致
- [√] 最近全量备份在 7 天内
- [√] 最近增量备份在 24 小时内
- [√] 日志归档延迟 < 10 分钟
- [√] 备份存储空间使用率 < 80%
- [√] 序列当前值已记录
- [√] DBLink 列表已记录
- [√] PL/SQL 对象编译状态正常
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与方案设计。
- 不执行任何备份操作（ALTER SYSTEM BACKUP）、不执行恢复操作（ALTER SYSTEM RECOVER）、不清理备份数据（ALTER SYSTEM DELETE BACKUP）、不修改备份配置（ALTER SYSTEM SET backup_dest）。
- 全程可追溯、无高危。

## 功能限制
- 不执行实际备份操作
- 不执行备份恢复操作
- 不清理备份数据
- 不修改备份目的地配置
- 不调用其它 Skill、不自动执行
- 仅适用于 OceanBase 4.x Oracle 租户，MySQL 租户请使用 `db-oceanbase-plan-backup-mysql`

## 版本兼容性
- 目标端 OceanBase 4.x Oracle 模式
- 视图前缀：`SYS.CDB_OB_BACKUP_*` / `SYS.DBA_OB_*`
- 备份介质支持：NFS / OSS / COS
- 备份类型支持：全量备份（FULL）/ 增量备份（INCREMENTAL）/ 日志归档（ARCHIVE LOG）
- 注意：Oracle 模式下使用 `ROWNUM` 替代 `LIMIT` 进行结果集限制

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x Oracle 租户，支持备份策略规划设计、备份状态监控、备份恢复方案设计（含 Oracle 租户特有对象：序列/同义词/DBLink/PL 对象）。