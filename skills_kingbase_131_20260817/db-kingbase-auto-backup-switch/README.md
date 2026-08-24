# Kingbase 自动备份策略启停开关

## 能力简介
本技能对 Kingbase 实例自动备份策略进行管理，覆盖归档模式启停、WAL归档路径配置、定时备份任务管理（sys_cron/sys_cron）、备份保留周期调整、维护窗口暂停备份。所有变更前有检查清单、后有验证、可追溯可回滚。

## 适用场景
- 自动备份策略管理与归档模式启停
- WAL归档路径配置与调整
- 备份周期与保留周期调整
- 维护窗口临时暂停归档
- 定时备份任务创建/删除/启停
- 流复制所需的wal_level和archive_mode配置

## 触发话术
- "开启Kingbase归档模式"
- "关闭自动备份"
- "配置WAL归档路径"
- "创建定时备份任务"
- "调整备份保留周期"
- "维护窗口暂停归档"
- "查看当前备份配置"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| action | string | 否 | | 操作：show/enable/disable/create/delete（可选） |

## 输出示例
```
=== Kingbase自动备份策略管理报告 ===
- 当前归档模式: off  [需开启]
- WAL级别: minimal  [需调整为replica]
- 归档命令: (未配置)
- WAL归档状态: archived_count=0, failed_count=0

操作: 开启归档模式
- ALTER SYSTEM SET archive_mode = 'on'
- ALTER SYSTEM SET wal_level = 'replica'
- ALTER SYSTEM SET archive_command = 'test ! -f /backup/wal/%f && cp %p /backup/wal/%f'
- 注意: archive_mode改为on需重启实例，本技能仅生成门禁式变更方案，须人工确认并在维护窗口重启，绝不自动重启

保留策略:
- WAL归档保留: 7天
- 全量备份保留: 30天
- 增量备份保留: 7天

建议:
1. 重启实例使archive_mode生效
2. 确保/backup/wal目录存在且磁盘空间充足
3. 配置归档目录的定期清理脚本
```

## 安全边界
- 本技能安全等级为 modify，仅执行可控轻量变更操作
- archive_mode变更为需重启的核心参数，本技能仅输出门禁式变更方案，绝不自动执行或重启实例
- 所有参数变更使用ALTER SYSTEM并支持回滚到原值
- 维护窗口暂停归档提供临时方案，操作后可恢复
- 定时任务管理基于sys_cron/sys_cron扩展，不直接执行备份命令

## 禁用场景
- 不执行实际的sys_basebackup或sys_dump备份操作
- 不删除已有的备份文件或WAL归档文件
- 不修改备份工具（如sys_basebackup、sys_dump）的配置文件
- 不清理归档目录中的历史文件
- 不在生产环境直接重启实例（仅提供配置变更，重启需人工确认）

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。
