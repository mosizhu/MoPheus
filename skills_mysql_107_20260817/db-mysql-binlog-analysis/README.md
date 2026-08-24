# MySQL Binlog 深度分析 说明文档

## 能力简介
只读对 MySQL Binlog 进行深度分析，覆盖事件审计、PITR 恢复方案、事务提取重放、CDC 同步分析、大事务检测、Binlog 统计与格式分析。

## 适用场景
- 数据误操作恢复（DROP TABLE/DELETE/UPDATE 误操作）
- 数据审计追踪（谁在什么时候修改了什么数据）
- CDC 数据同步方案设计（Canal/Debezium/Maxwell 集成）
- 大事务排查（导致复制延迟的事务定位）
- Binlog 空间增长分析与优化

## 触发话术
- "分析一下 Binlog 看谁改了数据"
- "基于 Binlog 设计 PITR 恢复方案"
- "找出导致复制延迟的大事务"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| analysis_type | string | 是 | | 分析类型：audit/pitr/extract/cdc/large_trx/statistics/format |
| time_range | string | 否 | | 时间范围（如 2024-01-01 10:00:00 到 2024-01-01 12:00:00） |

## 输出示例
```
=== 分析类型矩阵 ===
audit       事件审计        mysqlbinlog --base64-output=DECODE-ROWS
pitr        PITR恢复方案     mysqlbinlog --stop-datetime / --exclude-gtids
extract     事务提取        mysqlbinlog --include-gtids / --database
cdc         CDC方案分析     配置检查 + 工具选型
large_trx   大事务检测       mysqlbinlog + awk 分析
```

## 安全边界
- 本技能安全等级为 query，仅产出分析结果与恢复方案
- 不修改 Binlog 配置、不删除 Binlog 文件
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不执行实际数据恢复操作（仅产出恢复方案与命令）
- 不修改 Binlog 配置
- 不删除 Binlog 文件
- 不直接解析可能包含敏感数据的 Binlog 内容
- 不调用其他 Skill

## 版本记录
- 2026-08-17 整改：README 由非标模块（技能概述/核心能力/分析类型）重构为标准 8 模块；description 禁用场景归一为禁用场景；author 归一为出厂预置。
- 2026-08-15 初版。
