# Kingbase数据轻量变更

## 能力简介
本技能用于Kingbase数据轻量变更的评估与执行。支持数据查询与导出方案评估、UPSERT适用性判断、批量操作风险评估、事务控制方案评估、数据变更影响范围预判，以及安全的轻量数据变更操作。

## 适用场景
- 评估数据变更风险与影响范围
- 查询数据分布与统计信息
- 安全执行批量UPDATE/DELETE
- 执行UPSERT操作（INSERT ON CONFLICT）

## 触发话术
- "评估一下批量更新这个表的风险"
- "安全地更新一批数据"
- "执行UPSERT操作"
- "查看这个表的数据分布"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| schema_name | string | 否 | | Schema名称 |
| table_name | string | 否 | | 表名 |

## 输出示例
```
数据变更评估报告：
  - 表: public.orders
  - 总行数: 125,000
  - 预估影响行数: 5,200
  - 有主键: 是（支持UPSERT）
  - 风险等级: 中（建议分批执行）
  - 执行方案: 每批1000行，带WHERE和LIMIT

执行结果:
  - 已更新: 1000行
  - 剩余: 4200行（建议继续执行）
```

## 安全边界
- 本技能安全等级为 modify，以评估为主，小批量可执行安全变更
- UPDATE/DELETE必须带WHERE条件
- 批量操作使用LIMIT分批执行
- 所有操作可追溯、可审计

## 禁用场景
- 不执行无WHERE条件的DELETE/UPDATE
- 不执行TRUNCATE操作
- 不执行大批量（>1万行）自动变更
- 不在无主键/唯一索引表上执行UPSERT

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。
