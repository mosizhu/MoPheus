# Kingbase 临时文件与日志清理

## 能力简介
本技能对 Kingbase 实例临时文件和日志做安全清理，覆盖临时文件排查、过期日志清理、VACUUM执行、表膨胀整理、autovacuum调优评估。遵循「先评估、再清理、后验证」原则，所有变更前有检查清单、后有验证、可追溯。

## 适用场景
- 磁盘空间不足时的日志清理
- 临时文件整理与排查
- 过期日志归档前清理
- 表膨胀检测与VACUUM清理
- autovacuum配置评估与调优
- 死行比例高的表整理

## 触发话术
- "清理Kingbase日志"
- "磁盘空间不足，看看能清理什么"
- "执行VACUUM"
- "检查表膨胀"
- "清理临时文件"
- "调整autovacuum参数"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| retention_days | integer | 否 | 7 | 日志保留天数（默认7天） |

## 输出示例
```
=== Kingbase日志清理报告 ===
- 日志目录大小: 2.3GB
- 超过7天的日志文件: 15个 (1.8GB)
- 临时文件统计: 3个数据库产生临时文件，共500MB
- 表膨胀检查:
  * public.orders: 死行 50万 (25%) [建议VACUUM]
  * public.logs: 死行 10万 (5%) [正常]
- VACUUM执行: public.orders 已完成
- 清理后磁盘空间: 释放 1.8GB

建议:
1. 已清理过期日志文件，建议配置日志轮转
2. public.orders已执行VACUUM，建议监控autovacuum频率
3. 当前autovacuum_vacuum_scale_factor=0.2，可考虑调整为0.1
```

## 安全边界
- 本技能安全等级为 modify，仅执行可控轻量变更操作
- VACUUM（非FULL）不阻塞读写，风险可控
- VACUUM FULL会锁表，技能中明确提示需在维护窗口执行
- 日志清理仅删除超过保留期的文件，不删除当前活跃日志
- 所有变更前有检查清单、后有验证、可追溯

## 禁用场景
- 不清理当前正在写入的活跃日志文件
- 不清理WAL（sys_wal）目录中的文件
- 不删除数据文件或表空间文件
- 不执行VACUUM FULL（仅提供评估建议，实际执行需维护窗口）
- 不修改操作系统级别的磁盘分区配置

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。
