# MySQL InnoDB 引擎状态查询

## 能力简介
以只读方式查询 MySQL InnoDB 存储引擎的运行状态，包括 Buffer Pool 命中率与使用详情、Redo Log 配置与使用率、行锁统计、检查点与 LSN 状态及 InnoDB 关键参数基线对比。事务隔离级别与间隙锁相关内容以 db-mysql-lock-status-query 为权威，本技能仅交叉引用。本技能为只读，自包含、单一职责。

## 适用场景
- 检查 Buffer Pool 命中率和内存使用状态
- 监控 Redo Log 配置、写入等待和检查点压力
- 查看行锁等待统计和行操作指标
- 检查 LSN 检查点状态和 InnoDB 关键参数基线

## 触发话术
- "查一下 Buffer Pool 的命中率"
- "看看 InnoDB 引擎的运行状态"
- "帮我检查 Redo Log 的使用情况"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |

## 输出示例
```
=== Buffer Pool状态 ===
命中率: 98.5%
总大小: 8GB  数据页: 7,450MB  空闲页: 320MB
脏页比例: 15.2%  年轻页比例: 72.3%

=== Redo Log状态 ===
log_waits: 0 (正常)
innodb_log_buffer_size: 64MB
innodb_flush_log_at_trx_commit: 1

=== 行锁统计 ===
行锁等待次数: 1,250
平均等待时间: 2.3ms  最大等待时间: 850ms

=== 关键参数基线 ===
innodb_buffer_pool_size: 8GB (物理内存的50%) [正常]
innodb_io_capacity: 2000 (SSD推荐值) [正常]
```

## 安全边界
- 本技能安全等级为 query，仅执行只读查询。
- 不修改任何 InnoDB 参数、不执行 Buffer Pool 预热、不执行 Redo Log 切换。
- 所有操作可追溯、可审计。

## 禁用场景
- 不修改 InnoDB 相关参数（如 innodb_buffer_pool_size、innodb_io_capacity 等）
- 不执行 Buffer Pool 预热操作、不执行 Redo Log 切换操作
- 事务隔离级别/间隙锁以 db-mysql-lock-status-query 为权威，本技能不重复展开、不修改

## 版本记录
- v1.0.0（2026-07-24）：按出厂标准化整改，safe_level 降为 query、tags 改为 db-query；裁剪「事务隔离级别/间隙锁」章节（交 lock-status-query 为权威，本技能仅交叉引用），移除原「InnoDB I/O容量调整/自适应哈希索引开关」等 modify 段落；收敛 description，补齐 frontmatter 与 README 8 模块。
