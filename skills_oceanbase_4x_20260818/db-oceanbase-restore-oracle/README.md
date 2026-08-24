# OceanBase Oracle 租户恢复执行 说明文档

## 能力简介
本技能为 OceanBase 4.x Oracle 租户提供恢复执行能力，支持全量物理恢复、PITR 时间点恢复、日志重做操作。恢复为高危操作，执行前须通过预检校验（备份集可用性/归档日志连续性/PITR 可行性）与二次确认，执行后提供进度跟踪、数据完整性校验及 Oracle 特有对象（序列/PL/SQL/DBLink）校验。仅适用于 Oracle 租户模式。

## 适用场景
- OceanBase Oracle 租户全量物理恢复（从备份集恢复整个租户）
- PITR 时间点恢复（恢复到指定时间点）
- 灾备切换场景下的租户恢复
- 数据误删后的紧急恢复
- 恢复任务执行、进度跟踪与完成确认
- Oracle 租户特有对象（序列/同义词/PL/SQL/DBLink）恢复后校验

## 触发话术
- "恢复 OceanBase Oracle 租户从最近一次备份"
- "OceanBase Oracle 租户 PITR 恢复到昨天下午 2 点"
- "OceanBase Oracle 租户灾备恢复"
- "OceanBase Oracle 租户数据误删了，帮我恢复"
- "查看 OceanBase Oracle 租户恢复进度"
- "OceanBase Oracle 租户重做日志归档"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 OceanBase 实例地址（host:port） |
| tenant_name | string | 是 | | 目标 Oracle 租户名（待恢复租户） |
| restore_type | string | 是 | | 恢复类型：full（全量恢复）/ pitr（时间点恢复）/ recover（仅日志重做） |
| restore_timestamp | string | 否 | | PITR 恢复目标时间点（格式：YYYY-MM-DD HH24:MI:SS，仅 pitr 类型必填） |
| source_backup_set_id | string | 否 | | 指定源备份集 ID（可选，不指定则使用最近一次全量备份） |
| description | string | 否 | | 恢复操作描述信息（可选） |

## 输出示例

```
=== OceanBase Oracle 租户恢复执行报告 ===

## 1. 租户信息
- 租户：oracle_tenant_01（Oracle 模式）
- 执行时间：2026-08-20 14:30:00

## 2. 恢复操作
- 恢复类型：pitr（PITR 时间点恢复）
- 目标时间点：2026-08-19 14:00:00
- 源备份集 ID：20260819_000001
- 备份目的地：oss://oceanbase-backup/oracle_tenant_01
- 执行命令：ALTER SYSTEM RESTORE TENANT 'oracle_tenant_01' FROM 'oss://...' UNTIL TIME = '2026-08-19 14:00:00'

## 3. 预检结果
- 备份集状态：可用（COMPLETED，2026-08-19 02:00:00）
- 备份集大小：120.50 GB
- 归档日志覆盖：覆盖（2026-08-19 02:00:00 ~ 2026-08-20 14:00:00）
- PITR 可行性：可行（备份时间点 ≤ 目标时间点 ≤ 归档日志截止时间）
- 恢复前 DBLink 数量：3（恢复后需手动重建）

## 4. 恢复进度
- 当前阶段：RESTORE（数据恢复阶段）
- 进度：65.30%
- 恢复数据量：78.50 GB / 120.50 GB
- 已耗时：1800 秒

## 5. 恢复结果
- 最终状态：成功
- 恢复 SCN：1765432109876543210
- 恢复时间点：2026-08-19 14:00:00
- 总耗时：3600 秒

## 6. 校验结果
- 租户状态：NORMAL
- 数据完整性：通过
- 关键表数量：256 张
- 总数据量：120.50 GB
- 序列当前值：已校对（通过）
- PL/SQL 无效对象：0（恢复前 0 / 恢复后 0）
- DBLink 状态：需手动重建（已记录恢复前 3 个 DBLink）

## 7. Oracle 租户特别提醒
- DBLink 不包含在备份中，恢复后需手动重建，恢复前 DBLink 列表已记录
- 序列（SEQUENCE）当前值已记录，恢复后请校对并调整
- PL/SQL 对象编译状态已检查，如有无效对象请重新编译
- 同义词（SYNONYM）和目录对象（DIRECTORY）恢复后需验证

## 8. 后续操作建议
- 恢复完成后立即进行一次全量备份
- 手动重建 DBLink（参考恢复前记录的 DBLink 列表）
- 校对序列当前值，按需调整
- 重新编译无效 PL/SQL 对象
- 验证业务功能是否正常
```

## 安全边界
- 本技能安全等级为 modify（高危），执行恢复 DDL 命令，不可逆操作。
- 恢复会覆盖目标租户数据，执行前须二次确认。
- 所有操作可追溯、可审计。
- 恢复命令为异步执行，需通过视图查询确认完成状态。
- DBLink 不包含在备份中，恢复后需手动重建。

## 功能限制
- 不执行备份操作（ALTER SYSTEM BACKUP）
- 不清理备份数据（ALTER SYSTEM DELETE BACKUP）
- 不修改备份目的地配置（ALTER SYSTEM SET backup_dest）
- 恢复前必须确认目标租户处于非运行状态或无业务访问
- 不调用其它 Skill、不自动执行、仅按需手动触发
- 仅适用于 OceanBase 4.x Oracle 租户，MySQL 租户请使用 `db-oceanbase-restore-mysql`

## 版本兼容性
- 支持 OceanBase 4.x Oracle 租户模式
- 视图前缀：`SYS.`（如 `SYS.CDB_OB_RESTORE_PROGRESS`）
- 使用 `ROWNUM` 分页（Oracle 模式不支持 LIMIT），`SYSDATE - INTERVAL` 进行时间运算
- 恢复命令：`ALTER SYSTEM RESTORE TENANT` / `ALTER SYSTEM RECOVER TENANT`
- 3.x 版本部分视图名称与恢复流程有差异，不在本技能支持范围内

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x Oracle 租户实现物理恢复、PITR 恢复、日志重做、进度跟踪、Oracle 特有对象校验与恢复后校验。