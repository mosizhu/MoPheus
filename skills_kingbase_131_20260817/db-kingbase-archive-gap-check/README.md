# db-kingbase-archive-gap-check
## 能力简介
Kingbase WAL 归档连续性（断档/间隙）核查技能。通过 sys_stat_archiver 统计与归档目录只读扫描，核查已归档 WAL 段是否连续、是否存在缺失段、最近归档进度与失败计数，并核对时间线一致性，评估 PITR 恢复的连续性。仅查询与只读列举，不触发归档、不删移归档文件。

## 适用场景
- PITR（基于时间点恢复）可用性巡检
- 归档链路异常（归档停滞 / failed_count 增长）排查
- 备份连续性核对：归档段序列是否存在空洞
- 时间线切换后归档段齐全性确认

## 触发话术
- "帮我查下 WAL 归档有没有断档"
- "PITR 还能不能做，归档连续吗"
- "sys_stat_archiver 里 failed_count 在涨，看看咋回事"
- "归档目录里 WAL 段是不是缺了一段"

## 入参说明
- instance_host（string，选填）：目标 Kingbase 实例主机（主库或任一可查 sys_stat_archiver 的节点）。
- db_name（string，选填）：目标数据库名。
- port（int，选填）：实例端口，默认 54321。

## 输出示例
```
归档配置: archive_mode=on, wal_level=replica, archive_command=sys_rman ...
sys_stat_archiver:
  archived_count=12345, last_archived_wal=0000000200000000000000A1
  failed_count=0, last_archived_time=2026-08-17 10:05:00
段序列扫描: 00000002... 连续无空洞，timeline 与当前(2)一致
结论: 归档连续、无断档，PITR 恢复链路完整，风险低。
```

## 安全边界
- 安全等级 `safe_level: query`：仅执行只读 SQL（sys_stat_archiver、sys_settings、sys_control_checkpoint() 等）与归档目录只读列举（ls/find）。
- 不写库、不改参数、不重启、不删移任何归档文件、不触发归档。

## 禁用场景
- 不触发 / 强制归档
- 不修改 archive_mode / archive_command / wal_level
- 不删除 / 移动 / 重命名归档 WAL 文件
- 不重启 / 关闭实例
- 不执行任何写操作 / DDL / DML

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
