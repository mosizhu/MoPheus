# OceanBase Oracle 租户 DDL/DML 执行 说明文档

## 能力简介
本技能为 OceanBase 4.x Oracle 租户提供 DDL 与 DML 执行能力，覆盖表结构变更（CREATE/ALTER/DROP TABLE、索引、视图、分区、SEQUENCE、SYNONYM）、数据查询与订正（SELECT/INSERT/UPDATE/DELETE/MERGE INTO）。所有变更操作前须通过安全检查清单，DELETE 必带 WHERE+ROWNUM。仅适用于 Oracle 租户模式。

## 适用场景
- 日常 OceanBase Oracle 租户的表结构变更（新建表、修改列、增减索引、创建视图）
- 数据查询与核对（SELECT 数据探查、聚合统计、分布分析）
- 数据订正（安全 MERGE INTO、批量 UPDATE、安全批量 DELETE）
- Oracle 兼容对象管理（创建/删除 SEQUENCE、SYNONYM）
- 业务变更前的数据准备与变更后的数据校验
- 执行前影响范围预估（通过 SELECT COUNT 预估 DML 影响行数）

## 触发话术
- "帮我创建一个 Oracle 租户的表"
- "修改 Oracle 租户的表结构，添加一列"
- "查询 Oracle 租户的订单数据"
- "帮我做一次 Oracle 租户的安全数据订正"
- "批量更新 Oracle 租户的数据"
- "对 Oracle 租户执行安全 DELETE"
- "OceanBase Oracle 租户怎么建分区表"
- "帮我执行 MERGE INTO 操作"
- "创建 Oracle 租户的 SEQUENCE"
- "创建 SYNONYM 同义词"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标 OceanBase 实例地址（host:port） |
| tenant_name | string | 是 | | 目标 Oracle 租户名 |
| schema_name | string | 否 | | 目标 Schema 名（Oracle 模式下等同于用户名） |
| table_name | string | 否 | | 目标表名（DDL/DML 操作时指定） |
| sql_text | string | 否 | | 待执行的 SQL 语句，或待预估影响范围的 WHERE 条件 |
| operation_type | string | 是 | | 操作类型：ddl / dml_select / dml_insert / dml_update / dml_delete / dml_merge |

## 输出示例

```
# OceanBase Oracle 租户 DDL/DML 执行报告

## 1. 租户信息
- 租户：ob_oracle_tenant（Oracle 模式）
- Schema：ORDER_SCHEMA
- 执行时间：2026-08-20 14:00:00

## 2. 操作详情
- 操作类型：DML_MERGE
- 目标表：ORDERS
- 执行 SQL：
MERGE INTO ORDER_SCHEMA.ORDERS t
USING (SELECT 1001 AS id, 'new_name' AS name, 99.99 AS amount FROM DUAL) s
ON (t.id = s.id)
WHEN MATCHED THEN UPDATE SET t.name = s.name, t.amount = s.amount
WHEN NOT MATCHED THEN INSERT (id, name, amount) VALUES (s.id, s.name, s.amount);

## 3. 安全检查
- 租户状态：NORMAL
- 表大小：12.56 GB
- 活跃事务：2
- 预估影响行数：1

## 4. 执行结果
- 执行状态：成功
- 影响行数：1
- 执行耗时：0.15 秒

## 5. 校验结果
- 数据校验：行数一致
- 抽样数据：
  ID=1001, NAME='new_name', AMOUNT=99.99

## 6. Oracle 租户特别提醒
- Oracle 模式使用 ROWNUM 限制分页，不支持 LIMIT 语法
- MERGE INTO 替代 MySQL 的 INSERT ON DUPLICATE KEY UPDATE
- SEQUENCE 当前值已记录，注意恢复后校对

## 7. 备注
- 回滚方案：DELETE FROM ORDER_SCHEMA.ORDERS WHERE id = 1001;
```

## 安全边界
- 安全等级为 modify（db-modify），执行 DDL/DML 变更操作。
- **红线禁止**：不执行 DROP TABLESPACE（不可逆破坏性操作）。
- 不修改系统配置/参数（ALTER SYSTEM SET）、不执行 GRANT/REVOKE/KILL 等高危指令。
- DELETE 操作前必须先备份数据（CREATE TABLE ..._bak AS SELECT），且必带 WHERE 与 ROWNUM。
- 所有 DDL/DML 变更前须通过安全检查清单（租户状态/表大小/活跃事务/影响预估）。

## 功能限制
- 不执行 DROP TABLESPACE 等不可逆破坏性操作
- 不修改系统配置/参数
- 不执行 GRANT/REVOKE/KILL 等高危指令
- DELETE 必带 WHERE+ROWNUM，且执行前须备份数据
- Oracle 模式使用 ROWNUM 分页，不支持 LIMIT 语法
- DDL 操作不自动选择 ONLINE/OFFLINE 方式，由用户自行评估
- 不调用其它 Skill、不自动执行
- 仅适用于 OceanBase 4.x Oracle 租户，MySQL 租户请使用 `db-oceanbase-execute-mysql`

## 版本兼容性
- 目标端 OceanBase 4.x Oracle 模式
- DDL 支持：`CREATE TABLE` / `ALTER TABLE` / `DROP TABLE` / `TRUNCATE TABLE` / `CREATE INDEX` / `DROP INDEX` / `CREATE VIEW` / `DROP VIEW` / `RENAME` / `CREATE SEQUENCE` / `ALTER SEQUENCE` / `DROP SEQUENCE` / `CREATE SYNONYM` / `DROP SYNONYM`
- DML 支持：`SELECT` / `INSERT` / `INSERT ALL` / `UPDATE` / `DELETE` / `MERGE INTO`
- 分区支持：`RANGE` / `LIST` / `HASH`
- 分页方式：`ROWNUM`（Oracle 模式不支持 LIMIT）
- 状态查询视图：`SYS.DBA_OB_TENANTS` / `SYS.CDB_OB_TRANS_ALL` / `SYS.DBA_TABLES` / `SYS.DBA_SEGMENTS` / `SYS.DBA_INDEXES` / `SYS.DBA_SEQUENCES` / `SYS.DBA_SYNONYMS`
- 表选项：`COMPRESSION` / `REPLICA_NUM` / `BLOCK_SIZE` / `TABLEGROUP`

## 版本记录
- v1.0.0（2026-08-20）：初始版本，基于 OceanBase 4.x Oracle 租户，支持 DDL（表结构变更/索引/视图/分区/SEQUENCE/SYNONYM）和 DML（查询/插入/更新/删除/MERGE INTO）执行，含安全检查与执行后校验，遵循 Oracle 模式语法规范（ROWNUM 分页）。