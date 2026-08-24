# db-kingbase-partition-manage

## 能力简介

Kingbase分区表专项管理技能。核心能力：分区创建/拆分/合并/删除、分区归档策略、分区性能优化、分区维护。适用场景：大表分区管理、按时间归档、查询性能优化。禁用场景：不直接执行分区数据迁移（建议ETL工具）。

## 适用场景

- 大表分区管理（RANGE / LIST / HASH）
- 按时间/业务维度历史数据归档
- 分区新增、拆分、合并与维护
- 分区裁剪验证与查询性能优化
- 过期分区解绑（DETACH）与归档移交

## 触发话术

- "给这张大表建个按月的 Range 分区"
- "把 2023 年的旧分区归档掉"
- "新增下一季度的分区"
- "拆分这个太大的分区"
- "看看分区裁剪有没有生效"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|-------|------|-----|-------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| schema_name | string | 否 | public | Schema名称 |
| table_name | string | 否 | - | 表名（可选） |

## 输出示例

```
=== Kingbase 分区管理报告 ===
- 父表: public.orders（RANGE(create_date)）
- 分区数: 24，总大小: 480GB
- 2023 年旧分区: 已 DETACH 并归档移交至 orders_archive
- 新增分区: orders_2026 已创建
- 分区裁剪: EXPLAIN 确认仅扫描相关分区
```

## 安全边界

- 本技能安全等级为 modify，以评估与可控轻量变更为主
- 新增/拆分/合并分区等变更前有检查清单、后有验证
- 删除/归档分区须先 DETACH PARTITION 解绑，再归档移交，严禁裸 DROP TABLE
- 大表分区操作评估锁表影响，建议在维护窗口执行
- 不直接执行跨分区大批量数据迁移（建议 ETL 工具）

## 禁用场景

- 严禁直接使用 DROP TABLE 删除分区（须先 DETACH + 归档移交）
- 不直接执行跨分区大批量数据迁移
- 不执行 DROP DATABASE
- 不修改流复制拓扑配置

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。

