# db-kingbase-config-simple-modify 使用说明

## 能力简介
对运行时可改（context=user/db/sighup）的非核心参数执行轻量、可回滚的参数调整（ALTER SYSTEM SET / SET / ALTER DATABASE SET），变更前自动采集原值并生成回滚语句。本技能不触碰需重启的核心参数与安全配置。

## 适用场景
- 会话级/库级轻量参数调整（work_mem、statement_timeout 等）
- 日志阈值临时微调
- 临时性能参数变更（排查后还原）

## 触发话术
- “把某个库的 work_mem 临时调到 16MB”
- “临时把 statement_timeout 调大排查慢查询”
- “帮我把这个参数改一下，记得给我回滚语句”

## 入参说明
| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| instance_host | string | 是 | 无 | Kingbase 实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase 实例端口 |
| param_name | string | 是 | 无 | 目标参数名（须运行态可改非核心参数） |
| param_value | string | 是 | 无 | 目标参数值 |
| scope | string | 否 | db | user / db / system |

## 输出示例
```json
{
  "skill": "db-kingbase-config-simple-modify",
  "param": "work_mem",
  "old_value": "4MB",
  "new_value": "16MB",
  "scope": "db",
  "rollback": "ALTER DATABASE appdb SET work_mem = '4MB';",
  "safe": true
}
```

## 安全边界
- 禁止修改需重启的核心参数（shared_buffers、max_connections、listen_addresses 等）。
- 禁止修改认证/安全配置（sys_hba.conf、password_encryption、SSL 相关）。
- 禁止直接写 kingbase.conf 文件，统一走 ALTER SYSTEM/SET。
- 所有变更返回回滚语句并建议记录到变更工单，可追溯、可回滚。

## 禁用场景
- 不修改需重启生效的核心参数（shared_buffers/max_connections/listen_addresses 等）
- 不修改认证与安全配置（sys_hba.conf、password_encryption、SSL）
- 不直接编辑 kingbase.conf 文件
- 不执行任何数据变更或 DDL/DCL

## 版本记录
- v1.0.0（2026-07-27）：初始出厂版本
