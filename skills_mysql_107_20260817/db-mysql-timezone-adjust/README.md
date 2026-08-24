# MySQL 时区标准化调整

## 能力简介
本技能对 MySQL 时区参数执行可控轻量变更：查看当前时区配置、调整全局时区、调整会话时区、设置默认时区持久化。所有操作变更前记录原值，支持回滚。轻量化、自包含、不依赖其他 Skill。

## 适用场景
- 业务跨时区部署时统一数据库时区
- 修复时区不一致导致的时间查询偏差
- 数据库迁移后时区对齐
- 从 SYSTEM 时区切换为显式时区以避免OS层影响

## 触发话术
- "查看MySQL当前时区配置"
- "把数据库时区改成东八区"
- "设置全局时区为UTC"
- "持久化设置默认时区为Asia/Shanghai"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| action | string | 是 | | 操作类型：show/set_global/set_session/set_default |
| timezone | string | 否 | +08:00 | 目标时区：+08:00/UTC/SYSTEM/Asia/Shanghai |

## 输出示例
```
# 时区调整结果

> **实例**: prod-master:3306
> **操作**: 设置全局时区 (global_time_zone → +08:00)

| 参数 | 变更前 | 变更后 | 状态 |
|------|--------|--------|------|
| global_time_zone | SYSTEM | +08:00 | ✓ 已生效 |
| session_time_zone | SYSTEM | +08:00 | ✓ 已生效 |
| system_time_zone | CST | CST | - 未变更 |

### 验证
DB NOW: 2026-07-28 10:30:00
UTC NOW: 2026-07-28 02:30:00

### 回滚命令
SET GLOBAL time_zone = 'SYSTEM';
```

## 安全边界
- 本技能安全等级为 modify，仅执行 MySQL 时区参数调整
- 不修改操作系统时区、不执行数据时间字段批量转换
- 变更前记录原值，全程可追溯、可回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 禁用场景
- 不修改操作系统时区（OS timezone）
- 不执行数据时间字段的批量转换（DATETIME/TIMESTAMP 值变更需业务侧处理）
- 不调整 binlog 时区相关参数
- 命名时区（如 Asia/Shanghai）需OS已安装tzdata

## 版本记录
- v1.0.0（2026-07-28）：按出厂标准化规范新建，覆盖时区标准化调整轻量变更能力
