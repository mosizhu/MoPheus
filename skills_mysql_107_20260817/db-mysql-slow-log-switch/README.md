# MySQL 慢查询日志开关控制

## 能力简介
本技能对 MySQL 慢查询日志执行可控轻量变更：开启/关闭慢日志（slow_query_log）、调整慢查询阈值（long_query_time）、设置日志输出方式（log_output）。所有操作变更前记录原值，支持回滚。轻量化、自包含、不依赖其他 Skill。

## 适用场景
- 性能问题排查时临时开启慢日志采集
- 调整慢查询阈值以捕获不同级别的慢SQL
- 切换日志输出方式（FILE ↔ TABLE）
- 排查结束后关闭慢日志减少性能开销

## 触发话术
- "开启这台MySQL的慢查询日志"
- "把慢查询阈值调成0.5秒"
- "关闭慢日志"
- "查看当前慢日志配置"
- "把慢日志输出改成TABLE"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| action | string | 是 | | 操作类型：on/off/set_threshold/set_output/show |
| long_query_time | number | 否 | 1 | 慢查询阈值（秒），set_threshold时使用 |
| log_output | string | 否 | FILE | 日志输出方式：FILE/TABLE/NONE，set_output时使用 |

## 输出示例
```
# 慢查询日志开关变更结果

> **实例**: prod-master:3306
> **操作**: 开启慢查询日志 (slow_query_log ON)

| 参数 | 变更前 | 变更后 | 状态 |
|------|--------|--------|------|
| slow_query_log | OFF | ON | ✓ 已生效 |
| long_query_time | 10.000000 | 1.000000 | ✓ 已生效 |
| log_output | FILE | FILE | - 未变更 |

### 回滚命令
SET PERSIST slow_query_log = OFF;
SET PERSIST long_query_time = 10;
```

## 安全边界
- 本技能安全等级为 modify，仅执行慢查询日志相关参数的开关与阈值调整
- 不修改慢日志文件路径、不清理已有慢日志文件
- 不调整其他日志参数（general_log / binlog）
- 变更前记录原值，全程可追溯、可回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 禁用场景
- 不修改慢日志文件路径（slow_query_log_file）
- 不清理/删除已有慢日志文件或表数据
- 不调整其他日志参数（general_log / binlog 配置）
- 不执行 ANALYZE TABLE 或索引变更操作

## 版本记录
- v1.0.0（2026-07-28）：按出厂标准化规范新建，覆盖慢查询日志开关控制轻量变更能力
