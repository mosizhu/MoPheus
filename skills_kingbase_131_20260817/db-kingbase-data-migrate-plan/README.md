# db-kingbase-data-migrate-plan

## 能力简介

Kingbase大批量数据迁移/订正方案设计技能。核心能力：针对跨实例大批量数据迁移或订正生成方案——分批策略、传输方式（dump/INSERT...SELECT/逻辑复制）、一致性校验、失败回滚与割接步骤。

## 适用场景

- 跨实例大表迁移
- 历史数据归档迁移
- 批量数据订正方案设计
- 在线不停服数据迁移
- 数据库迁移割接规划

## 触发话术

- "帮我处理一下与 data-migrate-plan 相关的问题"
- "分析/输出 data-migrate-plan 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-data-migrate-plan",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不直接执行数据迁移（不运行 sys_dump/INSERT SELECT/逻辑复制）
- 不修改源端表结构
- 不删除数据
- 不执行数据订正的 UPDATE/DELETE
- 仅产出方案、命令与步骤
- 实际迁移由 DBA 按方案执行

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
