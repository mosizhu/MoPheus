# Kingbase表结构轻量变更

## 能力简介
本技能用于Kingbase表结构轻量变更的评估与执行。支持DDL风险评估查询、分区管理查询、索引创建方案评估、VACUUM/ANALYZE方案评估、表膨胀检测，以及小表的安全轻量DDL操作。

## 适用场景
- 评估表结构变更风险
- 查询分区表适用性与分区详情
- 索引添加方案评估与创建
- 表膨胀检测与VACUUM优化

## 触发话术
- "评估一下给这个表加索引的风险"
- "查看哪些表膨胀严重，需要VACUUM"
- "给这个小表加一列"
- "查看表的分区情况"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| schema_name | string | 否 | public | Schema名称 |
| table_name | string | 否 | | 表名（可选） |

## 输出示例
```
DDL风险评估结果：
  - 表: public.orders
  - 大小: 45MB（小表，可安全操作）
  - 现有索引: 3个
  - 死元组比例: 2.1%（正常）
  - 建议: 可使用CONCURRENTLY创建索引

索引创建方案:
  CREATE INDEX CONCURRENTLY idx_orders_created_at ON public.orders(created_at);
```

## 安全边界
- 本技能安全等级为 modify，以评估为主，小表可执行轻量变更
- 大表(>1GB)仅提供方案，不自动执行
- 索引创建使用CONCURRENTLY避免锁表
- 所有操作可追溯、可审计

## 禁用场景
- 不直接执行大表DDL操作
- 不执行DROP TABLE/DROP DATABASE
- 不执行TRUNCATE操作
- 不删除已有索引（仅评估）

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。
