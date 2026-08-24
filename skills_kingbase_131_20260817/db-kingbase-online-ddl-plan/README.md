# db-kingbase-online-ddl-plan

## 能力简介

Kingbase大表在线DDL方案设计技能。核心能力：针对大表DDL生成在线变更方案——sys_repack在线表重建、CREATE INDEX CONCURRENTLY、VACUUM FULL替代方案、锁级别分析与限速参数。

## 适用场景

- 大表加列/改类型/加索引等需在线变更
- 表膨胀治理（VACUUM FULL替代方案）
- 大表在线表重建
- DDL锁级别评估与限速规划

## 触发话术

- "帮我处理一下与 online-ddl-plan 相关的问题"
- "分析/输出 online-ddl-plan 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-online-ddl-plan",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不直接执行DDL（ALTER TABLE/CREATE INDEX等）
- 不直接执行 sys_repack 命令
- 不修改表数据
- 不执行 VACUUM FULL
- 仅输出方案与命令步骤，由运维在低峰期执行
- 不执行 DROP TABLE/DROP DATABASE

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
