# MySQL 容量与存储空间状态查询 说明文档

## 能力简介
只读查询 MySQL 实例的容量与存储空间使用状态，包括数据库大小排名、表空间占用、自增 ID 使用率预警、表碎片率检测、分区表分布及数据冷热分析。通过内置诊断链对空间问题定位并生成优化评估建议报告（不执行任何变更）。

## 适用场景
- 查询数据库和表的空间使用情况
- 检测空间增长趋势和表膨胀问题
- 自增列耗尽预警（使用率分级告警）
- 分区表分布查询与数据冷热分析
- 表碎片率检测与无主键表风险排查
- Binlog 空间占用评估与清理建议

## 触发话术
- "查一下各个数据库的大小和表空间占用"
- "看看哪些表的自增 ID 快用完了"
- "查询表碎片率和分区分布情况"
- "评估一下 Binlog 占了多少空间，要不要清理"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL 实例端口 |
| schema_name | string | 否 | | 指定数据库名（可选，为空则查全部） |

## 输出示例
```
=== 数据库大小排名 TOP5 ===
business_db    12,450.30 MB (85张表)
order_db        8,320.15 MB (42张表)
user_db         3,210.80 MB (28张表)

=== 自增ID预警 ===
order_db.orders.id (INT)  使用率: 82.5% [高风险]

=== 碎片率 TOP5 ===
log_db.access_log  碎片率: 35.2%  碎片空间: 1,280 MB

=== Binlog评估 ===
当前Binlog占用: 18.5 GB，保留策略: expire_logs_days=7，建议维持≥3天
清理建议命令(由DBA执行，本技能不执行): PURGE BINARY LOGS BEFORE '...'
```

## 安全边界
- 本技能安全等级为 query，仅执行只读查询与评估，不执行任何变更操作
- 不涉及任何高危操作（数据删除、表结构销毁、实例下线、参数修改、PURGE BINLOG 等）
- 所有处置命令仅以建议形式输出，由对应 owner 技能（db-mysql-binlog-manage）或 DBA 在授权后执行
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不执行任何数据删除操作
- 不执行表空间收缩（OPTIMIZE TABLE、ALTER TABLE ENGINE）
- 不执行分区合并或分区管理操作
- 不执行任何参数修改或 PURGE BINLOG（实际执行归 db-mysql-binlog-manage 统一 owner）

## 版本记录
- 2026-07-24 整改：safe_level 由 modify 调整为 query；tags 由 db-modify 调整为 db-query；Binlog 清理由"执行"改为"仅评估不执行"（实际 PURGE 归 db-mysql-binlog-manage）；补全 params/author/update_time；收敛 description 三要素；移除正文独立场景字段。
- 2026-07-21 初版。
