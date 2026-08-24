# MySQL 错误日志查询与分析 说明文档

## 能力简介
只读定位并读取 MySQL 错误日志（error log）路径，解析启动/关闭/崩溃/InnoDB/主从复制等错误与告警条目，聚合近期关键异常并给出初步处置方向（崩溃恢复、表损坏修复、复制错误排查），作为故障排查的首要日志取证入口。

## 适用场景
- 实例启动失败、异常重启、OOM、磁盘异常时的首要日志取证
- InnoDB 报错、主从复制中断等故障的根因线索定位
- 巡检错误日志中的 [Warning] 风险项

## 触发话术
- "帮我看看 MySQL 错误日志里最近的报错"
- "实例又重启了，查一下错误日志是什么原因"
- "InnoDB 报错了，从错误日志里找下根因"
- "复制中断了，错误日志里有什么线索"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| log_path | string | 否 | | 错误日志文件路径，缺省时按 @@log_error 自动探测 |
| lines | integer | 否 | 200 | 回看最近行数 |
| keyword | string | 否 | | 按关键字过滤（Aborting/InnoDB/timeout/replication） |

## 输出示例
```
错误日志路径: /var/log/mysqld.log
最近致命错误:
  [ERROR] [MY-011906] InnoDB: Database page corruption on disk...
  [ERROR] Aborting
初步方向: 疑似 InnoDB 数据页损坏，建议 innodb_force_recovery 只读导出或从库重建（高危，移交人工）
复制错误: 无
Warning 风险项:
  [Warning] Insecure configuration: root account has no password
  → 移交 password-check / permission-scan
```

## 安全边界
- 本技能安全等级为 query，仅执行只读查询与日志路径探测，不读取或解析任何系统日志文件
- 不修改参数、不启停实例、不清理日志、不自动执行修复
- 所有处置仅以建议命令形式输出，由人工授权后执行
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不修改任何参数或数据、不执行实例启停
- 不清理或截断错误日志文件
- 不自动执行任何修复操作
- 审计合规类日志移交 log-audit-show；慢查询日志移交 slow-query-find/slow-log-switch；binlog 分析移交 binlog-analysis

## 版本记录
- 2026-08-17 初版：新增错误日志只读查询与异常分析能力，补齐现有慢日志/binlog/审计日志技能之外的错误日志取证缺口。
