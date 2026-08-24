# MySQL 统计信息刷新与直方图维护 说明文档

## 能力简介
本技能刷新表统计信息、维护列直方图，帮助优化器获得准确基数估算；非破坏性、可回滚、低峰期执行。

## 适用场景
- 优化器因统计过期选错索引/执行计划
- 倾斜分布列基数估算偏差大，建立直方图提升估算精度
- 大批量数据导入/删除后校准统计

## 触发话术
- "这条 SQL 突然变慢，是不是统计信息过期了"
- "帮我刷新一下这张表的统计信息"
- "这列数据很倾斜，建个直方图"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| table_name | string | 是 | | 目标表名（建议 schema.table） |

## 输出示例
```
执行：ANALYZE TABLE shop.orders;
直方图：ANALYZE TABLE shop.orders UPDATE HISTOGRAM ON status WITH 100 BUCKETS;
回滚：ANALYZE TABLE shop.orders DROP HISTOGRAM ON status;
验证：EXPLAIN 原查询确认执行计划改善
```

## 安全边界
- 安全等级为 modify（可控轻量变更），内置变更前检查清单与回滚方案。
- 非破坏性、不修改数据、低峰期执行、可留痕、可回滚。

## 禁用场景
- 不修改表结构、不修改数据
- 不重建表、不执行 OPTIMIZE/碎片整理
- 不调用其它 Skill

## 版本记录
- v1.0.0（2026-07-24）：新建。统计刷新与直方图维护，非破坏性可回滚。
