# db-kingbase-wal-manage

## 能力简介

Kingbase WAL日志管理技能。核心能力：WAL生成速率监控、WAL文件清理策略、归档策略配置、WAL保留参数调整、WAL诊断与故障处理。适用场景：WAL堆积处理、归档策略调整、WAL保留周期设置、WAL磁盘空间管理。禁用场景：不直接执行WAL文件删除（需DBA评估）。

## 适用场景

- WAL 生成速率监控与堆积诊断
- 归档策略评估与归档失败排查
- WAL 保留参数评估（wal_keep_size / max_slot_wal_keep_size / max_wal_size）
- WAL 磁盘空间预警与故障处理建议
- 复制槽导致的 WAL 堆积分析与清理建议

## 触发话术

- "WAL 堆积了，帮我看看原因"
- "检查归档状态是否正常"
- "wal_keep_size 该怎么设"
- "磁盘快满了，WAL 怎么处理"
- "复制槽堆积导致 WAL 涨了，怎么办"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|-------|------|-----|-------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |

## 输出示例

```
=== Kingbase WAL 管理评估报告 ===
- WAL 生成速率: 约 120 MB/min
- 当前 WAL 文件数: 86（约 1.3GB）
- 归档状态: archived_count=2048, failed_count=0 [正常]
- 复制槽堆积: 无 inactive 复制槽
- max_wal_size: 当前 1GB（建议 8GB，reload 生效）
- 磁盘使用率: 72%（警戒）
处置建议:
  * 调整 max_wal_size（reload 生效，附回滚 SQL）
  * 归档失败需人工修复归档命令
  * 严禁直接删除 WAL 文件
```

## 安全边界

- 本技能安全等级为 query，以监控、诊断、评估、建议输出为主
- WAL 保留参数（wal_keep_size / max_wal_size 等）仅提供 ALTER SYSTEM 方案与回滚 SQL，由人工确认后执行
- archive_mode 切换需重启实例，仅提供方案，不自动执行、不自动重启
- 不直接删除 WAL 文件（高危），删除动作需 DBA 评估后处理
- 复制槽清理仅提供评估建议，删除复制槽须人工确认

## 禁用场景

- 不直接删除 WAL 文件（sys_wal 目录文件）
- 不自动执行 archive_mode 切换（需重启）
- 不执行主从切换 / 故障转移
- 不修改流复制拓扑配置

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。

