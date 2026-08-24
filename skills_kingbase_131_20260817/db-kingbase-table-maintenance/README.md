# db-kingbase-table-maintenance

## 能力简介

Kingbase表级维护技能。核心能力：表膨胀检测与治理、autovacuum调优、手动VACUUM/ANALYZE执行、统计信息更新、表碎片评估。适用场景：表膨胀治理、统计信息更新、autovacuum策略调整、VACUUM FULL方案评估。禁用场景：不直接执行大表VACUUM FULL（建议分批或rebuild）。

## 适用场景

- 表膨胀检测与治理（死元组比例高、空间回收）
- 统计信息更新（ANALYZE）与陈旧统计检测
- autovacuum 全局与表级调优
- 表碎片评估与 VACUUM FULL / rebuild 方案评估
- 大表维护策略建议（分批、维护窗口）

## 触发话术

- "这个表膨胀很严重，怎么处理"
- "更新一下这张表的统计信息"
- "autovacuum 太慢，怎么调"
- "VACUUM FULL 这个大表安全吗"
- "帮我评估下表的碎片情况"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|-------|------|-----|-------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| schema_name | string | 否 | public | Schema名称 |
| table_name | string | 否 | - | 表名（可选） |

## 输出示例

```
=== Kingbase 表维护评估报告 ===
- 表: public.orders
- 大小: 12GB，死元组比例: 28% [建议 VACUUM FULL 或 rebuild]
- 统计信息: last_analyze 7天前 [建议 ANALYZE]
- autovacuum: 已开启，scale_factor=0.2（建议降至 0.05）
执行结果:
  - VACUUM (ANALYZE) public.orders 已完成（不锁表）
  - 建议大表 rebuild 在维护窗口执行
```

## 安全边界

- 本技能安全等级为 modify，以评估为主，小表可执行轻量维护
- 普通 VACUUM / ANALYZE 不锁表，风险可控，可直接执行
- VACUUM FULL / rebuild 会锁表，仅提供方案，须在维护窗口由人工执行
- 所有变更前有检查清单、后有验证、变更可评估回滚
- 不直接删除数据，不执行 TRUNCATE

## 禁用场景

- 不执行大表 VACUUM FULL（仅提供方案，需维护窗口）
- 不执行 TRUNCATE 操作
- 不删除业务表或分区数据
- 不修改实例级核心配置（如 shared_buffers）

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。

