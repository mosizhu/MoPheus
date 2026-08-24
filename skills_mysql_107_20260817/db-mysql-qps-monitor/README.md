# MySQL 实时性能监控

## 能力简介
本技能用于实时监控 MySQL 运行态指标并结构化展示。支持 QPS/TPS 统计、连接数与线程数监控、Buffer Pool 命中率、InnoDB 行操作计数、临时表与内存使用查询，帮助快速采集性能指标快照。本技能为只读采集工具，自包含、单一职责。

## 适用场景
- 性能指标实时监控与资源使用率检查
- 运行态指标快照采集与基线对照

## 触发话术
- "查看 MySQL 当前的 QPS 和 TPS 是多少"
- "采集一下当前的连接数和 Buffer Pool 命中率"
- "看一下实例的资源使用指标"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| metric_type | string | 否 | | 指标类型：qps/tps/connection/buffer/memory（可选） |

## 输出示例
```
性能快照结果：
  - 连接使用率: 45.2%（正常，阈值60%）
  - Buffer Pool命中率: 98.7%（正常，阈值95%）
  - 磁盘临时表比例: 3.2%（正常，阈值10%）
  - 慢查询总数: 5（正常，阈值10）
  - 锁等待数: 0（正常）
  - 长事务数: 0（正常）
  - 死锁次数: 0（正常）
```

## 安全边界
- 本技能安全等级为 query，以只读采集与展示为主，不涉及任何配置变更。
- 不执行 SET GLOBAL/SET PERSIST、不终止（KILL）会话、不触发告警。
- 所有操作可追溯、可审计。

## 禁用场景
- 不修改任何配置参数（不执行 SET GLOBAL/SET PERSIST）
- 不终止（KILL）会话、不触发告警通知
- 不执行巡检与故障应急采集（分别由 basic-check、emergency-plan 负责）
- 自包含、单一职责

## 版本记录
- v1.0.0（2026-07-24）：按出厂标准化整改，safe_level 降为 query、tags 改为 db-query；移除「一键巡检」（归还 basic-check）、「告警规则查询」（交 alert-rule）、「故障应急采集」（交 emergency-plan）三段，并移除原 modify 轻量变更段落；收敛 description，补齐 frontmatter 与 README 8 模块。
