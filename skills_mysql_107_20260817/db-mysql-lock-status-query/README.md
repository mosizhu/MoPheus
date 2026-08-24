# MySQL 锁与事务状态查询

## 能力简介
以只读方式查询 MySQL 实例的锁等待、MDL 锁、死锁日志、事务隔离级别、长事务列表和锁超时配置。本技能是「事务隔离级别 / 间隙锁」的权威技能（innodb-status-query 仅交叉引用本技能）。本技能为只读，自包含、单一职责。

## 适用场景
- 排查应用报告的锁等待超时问题
- 分析死锁日志并给出避免策略
- 查看当前活跃事务和长事务列表
- 诊断 MDL 锁阻塞 DDL 的问题
- 确认事务隔离级别与间隙锁行为

## 触发话术
- "查一下 MySQL 当前有没有锁等待"
- "帮我分析一下最近的死锁日志"
- "看看当前有哪些长事务"
- "确认下事务隔离级别和间隙锁行为"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |

## 输出示例
```
=== 当前锁等待 ===
等待事务: TRX_1234 (Thread 501)  SQL: UPDATE orders SET status='paid' WHERE id=1000
阻塞事务: TRX_1200 (Thread 488)  SQL: SELECT * FROM orders WHERE id=1000 FOR UPDATE
等待时长: 35秒

=== 活跃长事务 ===
TRX_1199  运行时长: 3200秒  Thread 475  db:order_db

=== 锁超时配置 ===
innodb_lock_wait_timeout: 50秒

=== 隔离级别（权威） ===
@@transaction_isolation: REPEATABLE-READ（默认，存在间隙锁）
```

## 安全边界
- 本技能安全等级为 query，仅执行只读查询。
- 不涉及任何写操作或参数修改。
- 所有操作可追溯、可审计。

## 禁用场景
- 不执行 KILL 事务或 KILL 连接操作
- 不修改事务隔离级别
- 不修改锁超时参数（innodb_lock_wait_timeout）
- 不启用/关闭死锁监控配置

## 版本记录
- v1.0.0（2026-07-24）：按出厂标准化整改，safe_level 降为 query、tags 改为 db-query；明确本技能为「事务隔离级别/间隙锁」权威（innodb-status-query 仅交叉引用），移除原「锁超时参数调整/隔离级别评估/死锁监控配置」等 modify 段落；收敛 description，补齐 frontmatter 与 README 8 模块。
