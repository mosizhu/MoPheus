# MySQL 分区表管理 说明文档

## 能力简介
分区策略评估与创建（RANGE/LIST/HASH/KEY/COLUMNS）、分区维护（ADD/DROP/SPLIT/MERGE/EXCHANGE/TRUNCATE）、分区裁剪分析、时间序列分区轮转、分区表性能诊断。

## 适用场景
- 大表分区管理（时间维度/范围维度/列表维度）
- 历史数据归档（EXCHANGE PARTITION 实现秒级归档）
- 分区性能优化（裁剪失效诊断、热点分区排查）
- 时间序列分区轮转（月度/日度分区自动维护）

## 触发话术
- "大表怎么分区"
- "用分区做历史数据归档"
- "分区裁剪失效怎么诊断"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| table_name | string | 是 | | 目标分区表名（如 orders 或 db.orders） |
| action | string | 是 | | 操作类型：analyze/add/drop/split/merge/exchange/reorganize/maintain |
| partition_spec | string | 否 | | 分区规格（如 RANGE COLUMNS(created_at) 或分区名 p202401） |

## 输出示例
```
=== 操作类型矩阵 ===
analyze  分区裁剪分析   无需回滚（只读）
add      添加新分区     DROP PARTITION
drop     删除分区(含数据) 从归档表恢复
split    分区拆分       REORGANIZE合并
exchange 分区交换(秒级归档) 再次EXCHANGE可逆
```

## 安全边界
- 本技能安全等级为 modify，所有变更包含回滚方案
- 大表分区操作建议在低峰期执行
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不执行 DROP TABLE
- 不执行跨分区大批量数据迁移
- EXCHANGE PARTITION 前必须确认目标表结构一致
- 变更前必须备份表结构（SHOW CREATE TABLE）
- 不调用其他 Skill

## 版本记录
- 2026-08-17 整改：README 由非标模块重构为标准 8 模块；description 禁用场景归一为禁用场景；author 归一为出厂预置。
- 2026-08-15 初版。
