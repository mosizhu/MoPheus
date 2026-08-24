# MySQL Performance Schema 深度诊断 说明文档

## 能力简介
Performance Schema 深度诊断，覆盖等待事件、语句摘要、内存分配、事务、文件 I/O、锁等待、复制延迟七大维度。

## 适用场景
- 性能瓶颈深度定位（CPU/IO/锁/内存）
- 内存泄漏诊断
- 事务阻塞与死锁根因分析
- I/O 热点文件排查
- Performance Schema 自身配置调优

## 触发话术
- "用 Performance Schema 分析性能瓶颈"
- "诊断内存泄漏"
- "分析锁等待链"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| diagnosis_type | string | 是 | | 诊断类型：wait_events/statements/memory/transactions/file_io/locks/replication |
| time_range | string | 否 | current | 时间范围：current(当前快照)/history(历史)/since_startup(启动以来) |

## 输出示例
```
=== 七大诊断维度 ===
wait_events   等待事件TOP分析     events_waits_summary_global_by_event_name
statements    语句摘要与执行统计   events_statements_summary_by_digest
memory        内存分配追踪         memory_summary_global_by_event_name
transactions  事务监控             events_transactions_current
file_io       文件I/O分析          file_summary_by_instance
locks         锁等待诊断           metadata_locks, data_lock_waits
replication   复制延迟诊断         replication_connection_status
```

## 安全边界
- 本技能安全等级为 query，仅执行只读查询与分析
- 不修改 Performance Schema 配置参数、不终止会话
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 仅只读查询与分析
- 不修改 Performance Schema 配置参数
- 不终止会话
- 不调用其他 Skill

## 版本记录
- 2026-08-17 整改：README 由非标模块重构为标准 8 模块；description 禁用场景归一为禁用场景；author 归一为出厂预置。
- 2026-08-15 初版。
