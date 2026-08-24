# OceanBase MySQL 租户 DDL/DML 执行 说明文档

## 能力简介
本技能为 OceanBase 4.x MySQL 租户提供 DDL 与 DML 执行能力，覆盖表结构变更（CREATE/ALTER/DROP TABLE、索引、视图、分区）、数据查询与订正（SELECT/INSERT/UPDATE/DELETE/UPSERT/REPLACE）。所有变更操作前须通过安全检查清单，DELETE 必带 WHERE+LIMIT。仅适用于 MySQL 租户模式。

## 适用场景
- 日常 OceanBase MySQL 租户的表结构变更（新建表、修改列、增减索引、创建视图）
- 数据查询与核对（SELECT 数据探查、聚合统计、分布分析）
- 数据订正（安全 UPSERT、批量 UPDATE、安全批量 DELETE）
- 业务变更前的数据准备与变更后的数据校验
- 执行前影响范围预估（通过 SELECT COUNT 预估 DML 影响行数）

## 触发话术
- "帮我创建一个 MySQL 租户的表"
- "修改 MySQL 租户的表结构，添加一列"
- "查询 MySQL 租户的订单数据"
- "帮我做一次安全的数据订正"
- "批量更新 MySQL 租户的数据"
- "对 MySQL 租户执行安全 DELETE"
- "OceanBase MySQL 租户怎么建分区表"
- "帮我执行 UPSERT 操作"
- "查看表结构并进行数据校验"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 OceanBase 实例地址（host:port） |
| tenant_name | string | 是 | | 目标 MySQL 租户名 |
| database_name | string | 否 | | 目标数据库名（DDL/DML 操作时指定） |
| table_name | string | 否 | | 目标表名（DDL/DML 操作时指定） |
| sql_text | string | 否 | | 待执行的 SQL 语句，或待预估影响范围的 WHERE 条件 |
| operation_type | string | 是 | | 操作类型：ddl / dml_select / dml_insert / dml_update / dml_delete / dml_upsert |

## 输出示例

```
# OceanBase MySQL 租户 DDL/DML 执行报告

## 1. 租户信息
- 租户：ob_mysql_tenant（MySQL 模式）
- 数据库：order_db
- 执行时间：2026-08-20 14:00:00

## 2. 操作详情
- 操作类型：DML_UPDATE
- 目标表：orders
- 执行 SQL：
UPDATE order_db.orders SET status = 'archived', updated_at = NOW()
WHERE status = 'inactive' AND created_at < DATE_SUB(NOW(), INTERVAL 1 YEAR)
LIMIT 1000;

## 3. 安全检查
- 租户状态：NORMAL
- 表大小：12.56 GB
- 活跃事务：2
- 预估影响行数：5000
- 预估分批次数：5

## 4. 执行结果
- 执行状态：成功
- 影响行数：1000
- 执行耗时：0.85 秒

## 5. 校验结果
- 数据校验：CHECKSUM 值一致
- 当前行数：5000000

## 6. 备注
- 回滚方案：UPDATE order_db.orders SET status = 'inactive' WHERE status = 'archived' AND updated_at = '2026-08-20 14:00:00';
```

## 安全边界
- 安全等级为 modify（db-modify），执行 DDL/DML 变更操作。
- **红线禁止**：不执行 DROP DATABASE（不可逆破坏性操作）。
- 不修改系统配置/参数（ALTER SYSTEM SET）、不执行 GRANT/REVOKE/KILL 等高危指令。
- DELETE 操作前必须先备份数据（CREATE TABLE ..._bak LIKE ...），且必带 WHERE 与 LIMIT。
- 所有 DDL/DML 变更前须通过安全检查清单（租户状态/表大小/活跃事务/影响预估）。

## 功能限制
- 不执行 DROP DATABASE 等不可逆破坏性操作
- 不修改系统配置/参数
- 不执行 GRANT/REVOKE/KILL 等高危指令
- DELETE 必带 WHERE+LIMIT，且执行前须备份数据
- DDL 操作不自动选择 INSTANT/INPLACE 算法，由用户自行评估
- 不调用其它 Skill、不自动执行
- 仅适用于 OceanBase 4.x MySQL 租户，Oracle 租户请使用 `db-oceanbase-execute-oracle`

## 版本兼容性
- 目标端 OceanBase 4.x MySQL 模式
- DDL 支持：`CREATE TABLE` / `ALTER TABLE` / `DROP TABLE` / `TRUNCATE TABLE` / `CREATE INDEX` / `DROP INDEX` / `CREATE VIEW` / `DROP VIEW` / `RENAME TABLE`
- DML 支持：`SELECT` / `INSERT` / `UPDATE` / `DELETE` / `INSERT ON DUPLICATE KEY UPDATE` / `REPLACE`
- 分区支持：`RANGE` / `LIST` / `HASH` / `KEY`
- 状态查询视图：`oceanbase.DBA_OB_TENANTS` / `oceanbase.CDB_OB_TRANS_ALL` / `information_schema.*`
- 表选项：`COMPRESSION` / `REPLICA_NUM` / `BLOCK_SIZE` / `TABLEGROUP`

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x MySQL 租户，支持 DDL（表结构变更/索引/视图/分区）和 DML（查询/插入/更新/删除/UPSERT）执行，含安全检查与执行后校验。