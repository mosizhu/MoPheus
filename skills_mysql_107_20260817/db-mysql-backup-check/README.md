# MySQL 备份状态与策略检查

## 能力简介
本技能以只读方式检查 MySQL 备份状态与策略，覆盖备份文件清单/大小/完整性预检、备份集元数据与备份方式核对、PITR 时间点恢复可行性评估（基于 Binlog 保留与备份集）、备份策略合理性分析与自动备份开关评估。本技能不执行任何写操作，自包含、单一职责。

## 适用场景
- 备份文件完整性校验与备份策略查询
- PITR 时间点恢复可行性评估
- 备份保留周期与自动备份开关（event_scheduler）合规评估

## 触发话术
- "检查一下最近的备份文件是否完整"
- "评估一下 PITR 恢复到昨天下午3点的可行性"
- "查看当前的备份策略与自动备份开关是否合理"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| backup_path | string | 否 | | 备份文件路径（可选） |

## 输出示例
```
备份状态检查：
  - 备份类型: mysqldump 逻辑备份
  - 文件大小: 2.3GB
  - 文件完整性: 通过
  - PITR可行性: 可恢复至最近Binlog位置
  - Binlog保留: 604800秒（7天）
  - 自动备份开关: event_scheduler=ON，存在 daily_backup 事件
  - 备份策略建议: 全量每日 + Binlog归档，保留周期满足 RPO
```

## 安全边界
- 本技能安全等级为 query，仅执行只读检查与可行性评估。
- 不涉及任何高危操作（实际备份、实际恢复、删除备份文件、修改配置参数）。
- 所有操作可追溯、可审计。

## 禁用场景
- 不执行实际备份操作（mysqldump / xtrabackup）
- 不执行实际恢复操作、不删除备份文件
- 不修改任何配置参数（含 binlog_expire_logs_seconds、event_scheduler）

## 版本记录
- v1.0.0（2026-07-24）：按出厂标准化整改，safe_level 降为 query、tags 改为 db-query；明确职责为「备份状态与策略检查」，移除原「Binlog过期清理策略调整」「事件调度器启停」等 modify 段落；收敛 description，补齐 frontmatter 与 README 8 模块。
