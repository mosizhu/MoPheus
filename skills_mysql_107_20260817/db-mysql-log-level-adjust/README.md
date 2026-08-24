# MySQL 日志级别动态微调

## 能力简介
本技能对 MySQL 日志级别执行可控轻量变更：调整错误日志详细级别（log_error_verbosity）、开启/关闭通用查询日志（general_log）、设置通用日志输出方式。所有操作变更前记录原值，支持回滚。轻量化、自包含、不依赖其他 Skill。

## 适用场景
- 排查问题时临时开启 general_log 捕获所有SQL
- 调整错误日志详细程度以获取更多/更少诊断信息
- 排查后关闭 general_log 降低性能开销
- 切换通用日志输出方式（FILE ↔ TABLE）

## 触发话术
- "把错误日志级别调成3"
- "开启通用查询日志"
- "关闭general_log"
- "查看当前日志级别配置"
- "把通用日志输出改成TABLE"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| action | string | 是 | | 操作类型：set_verbosity/general_on/general_off/set_general_output/show |
| log_error_verbosity | integer | 否 | 2 | 错误日志级别：1=ERROR/2=ERROR+WARNING/3=ERROR+WARNING+INFO |
| general_log_output | string | 否 | FILE | 通用日志输出方式：FILE/TABLE/NONE |

## 输出示例
```
# 日志级别变更结果

> **实例**: prod-master:3306
> **操作**: 调整错误日志级别 (log_error_verbosity → 3)

| 参数 | 变更前 | 变更后 | 状态 |
|------|--------|--------|------|
| log_error_verbosity | 2 | 3 | ✓ 已生效 |
| general_log | OFF | OFF | - 未变更 |

### 回滚命令
SET PERSIST log_error_verbosity = 2;
```

## 安全边界
- 本技能安全等级为 modify，仅执行日志级别与 general_log 参数微调
- 不修改 error_log 文件路径、不修改 binlog 配置
- 不清理/删除已有日志文件
- 变更前记录原值，全程可追溯、可回滚
- 仅按需手动触发，单次执行耗时 ≤3s

## 禁用场景
- 不修改 error_log 文件路径（log_error）
- 不修改 binlog 相关配置（log_bin / binlog_format 等）
- 不清理/删除已有日志文件或表数据
- 不调整慢查询日志参数（归 db-mysql-slow-log-switch）

## 版本记录
- v1.0.0（2026-07-28）：按出厂标准化规范新建，覆盖日志级别动态微调轻量变更能力
