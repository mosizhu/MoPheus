# MySQL GTID 管理与故障排查 说明文档

## 能力简介
GTID 状态查询、errant GTID 检测与修复、GTID 间隙处理、GTID purge、基于 GTID 的复制管理、GTID 跳过事务方案。

## 适用场景
- GTID 复制故障排查（IO/SQL 线程报错）
- Errant 事务检测与修复（主从 GTID 不一致）
- GTID 间隙填补（复制中断后恢复）
- 主从切换后 GTID 不一致处理
- 基于 GTID 的复制搭建

## 触发话术
- "GTID 复制报错怎么排查"
- "检测并修复 errant GTID"
- "GTID 间隙怎么补"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port） |
| action | string | 是 | | 操作类型：status/errant_check/errant_fix/gap_check/purge/skip/setup |

## 输出示例
```
=== 操作类型矩阵 ===
status        GTID状态查询        无风险（只读）
errant_check  Errant GTID检测     无风险（只读）
errant_fix    Errant GTID修复     高风险（不可逆，需DBA确认）
gap_check     GTID间隙检测        无风险（只读）
purge         GTID purge          高风险（不可逆）
skip          跳过指定事务        高风险（不可逆）
setup         GTID复制搭建        中风险（可控）
```

## 安全边界
- 本技能安全等级为 modify，只读查询无风险，变更类操作前必须确认备份完整
- 所有高危操作（errant_fix/purge/skip）可回滚（通过备份恢复）
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用

## 禁用场景
- 不跳过未知事务（仅跳过已确认可跳过的事务）
- 不修改 GTID_MODE（ON/OFF 切换需维护窗口）
- 不执行 DROP DATABASE
- 变更前必须确认备份完整
- errant GTID 修复需 DBA 确认业务影响
- 空事务注入不可逆，需通过备份恢复
- 不调用其他 Skill

## 版本记录
- 2026-08-17 整改：README 由非标模块重构为标准 8 模块；description 禁用场景归一为禁用场景；author 归一为出厂预置。
- 2026-08-15 初版。
