# db-kingbase-replica-repair-plan

## 能力简介

Kingbase复制中断修复方案生成技能。核心能力：覆盖WAL间隙、复制槽失效、数据分歧等典型中断场景，产出跳过事务、重建备库(sys_basebackup)、复制槽重建步骤与风险评估。

## 适用场景

- 备库复制因报错中断（Replication_SQL_Running=No）
- 需生成WAL间隙填补/备库重建/复制槽修复步骤
- 主备数据不一致排查
- 复制槽失效修复

## 触发话术

- "帮我处理一下与 replica-repair-plan 相关的问题"
- "分析/输出 replica-repair-plan 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-replica-repair-plan",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不实际执行复制修复操作
- 不跳过未知事务（需DBA评估业务影响后人工执行）
- 不重建实例
- 不修改业务数据
- 不修改复制配置参数
- 不执行主从切换
- 仅产出修复方案与命令步骤

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
