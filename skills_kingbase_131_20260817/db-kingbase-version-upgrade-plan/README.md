# db-kingbase-version-upgrade-plan

## 能力简介

Kingbase版本升级与迁移策略顾问技能。覆盖V8R6→V9升级评估、前置兼容性检查清单、sys_upgrade升级工具使用指南、Oracle兼容模式迁移、回滚预案与执行runbook。

## 适用场景
- 用户规划Kingbase大版本升级
- 评估V8R6到V9迁移
- 需要升级前兼容性检查与回滚预案
- Oracle兼容模式迁移评估
- 流复制滚动升级规划

## 触发话术

- "帮我处理一下与 version-upgrade-plan 相关的问题"
- "分析/输出 version-upgrade-plan 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-version-upgrade-plan",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 不直接执行任何升级操作
- 不修改实例配置
- 不执行数据迁移
- 仅产出命令、步骤与检查清单
- Kingbase使用sys_前缀系统视图与sys_前缀工具名

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
