# db-kingbase-parameter-tune

## 能力简介

Kingbase参数优化与调优技能。核心能力：关键参数分析、参数优化建议生成、参数变更影响评估、参数基线对比、autovacuum调优、内存参数调优。适用场景：参数优化建议、性能瓶颈参数排查、参数基线评估、autovacuum策略调整。禁用场景：不直接执行需重启的核心参数修改、不修改实例启动配置。

## 适用场景

- 内存参数调优与基线评估（shared_buffers / work_mem / maintenance_work_mem / effective_cache_size）
- WAL 相关参数评估（max_wal_size / min_wal_size / checkpoint_completion_target / wal_compression）
- autovacuum 策略调优（scale_factor / cost_limit / max_workers）
- 连接与超时参数评估（max_connections / idle_in_transaction_session_timeout）
- 参数变更影响评估与回滚方案生成

## 触发话术

- "评估一下这个实例的参数配置是否合理"
- "shared_buffers / work_mem 该怎么调"
- "autovacuum 太慢，给个优化建议"
- "max_wal_size 设置多少合适"
- "生成一份参数调优建议和回滚方案"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|-------|------|-----|-------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| tune_scope | string | 否 | all | 调优范围：memory/wal/vacuum/connection/all |

## 输出示例

```
=== Kingbase 参数调优评估报告 ===
- 评估范围: memory / wal / vacuum
- shared_buffers: 当前 8GB（建议 16GB，需重启）
- work_mem: 当前 4MB（建议 40MB，reload 生效）
- max_wal_size: 当前 1GB（建议 8GB，reload 生效）
- autovacuum_vacuum_scale_factor: 0.2（建议 0.05，reload 生效）
变更影响:
  * reload 类参数可即时生效，已附回滚 SQL
  * 重启类参数（shared_buffers 等）仅提供方案，需维护窗口
```

## 安全边界

- 本技能安全等级为 query，以分析、评估、建议输出为主
- reload 类参数仅提供 ALTER SYSTEM 方案与回滚 SQL，由人工确认后执行
- 需重启的核心参数（shared_buffers / max_connections / wal_buffers / autovacuum_max_workers）仅提供评估建议，不自动执行
- 所有参数变更建议附带回滚方案与生效方式标注（reload / restart）
- 不直接修改实例启动配置文件（kingbase.conf）

## 禁用场景

- 不自动执行需重启的核心参数修改
- 不修改 kingbase.conf 实例启动配置
- 不执行 VACUUM FULL 等锁表操作
- 不做超出评估范围的破坏性配置变更

## 版本记录
- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。

