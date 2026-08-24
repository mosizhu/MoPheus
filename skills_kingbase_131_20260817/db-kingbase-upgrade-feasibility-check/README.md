# db-kingbase-upgrade-feasibility-check

## 能力简介

KingbaseES 升级可行性核查技能。基于当前版本、目标版本、扩展/自定义对象、磁盘空间、停机窗口与废弃参数，评估大/小版本升级是否可行，输出 Go/No-Go 结论与前置整改清单。

## 适用场景
- V8R6→V9 等大版本升级前的可行性评审
- 升级阻塞项排查（扩展/自定义对象/磁盘/停机窗口）
- 回滚可行性与整改清单梳理

## 触发话术
- "帮我处理一下与 upgrade-feasibility-check 相关的问题"
- "核查从 V8R6 升级到 V9 是否可行，给出 Go/No-Go"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |
| current_version | string | 否 | - | 当前版本，如 V8R6 |
| target_version | string | 否 | - | 目标版本，如 V9 |

## 输出示例

```json
{
  "skill": "db-kingbase-upgrade-feasibility-check",
  "safe": true,
  "result": "可行性核查框架结果 + 前置整改清单 + Go/No-Go 结论"
}
```

## 安全边界
- 仅输出只读核查与结论，不执行升级、不修改配置、不启停实例

## 禁用场景
- 不执行 sys_upgrade 升级
- 不修改实例配置
- 不启停实例
- 不做实际数据搬迁

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
