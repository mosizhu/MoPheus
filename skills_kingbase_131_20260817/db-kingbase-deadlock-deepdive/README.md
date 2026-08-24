# db-kingbase-deadlock-deepdive

## 能力简介

Kingbase死锁根因深挖技能。核心能力：解析死锁日志、分析锁顺序与行锁持有等待关系、定位回滚选择逻辑、给出复现步骤与预防建议。

## 适用场景

- 发生死锁后的根因分析
- 高频死锁的预防性排查
- 并发事务加锁顺序冲突诊断
- 隔离级别与锁策略评审
- 锁等待链分析

## 触发话术

- "帮我处理一下与 deadlock-deepdive 相关的问题"
- "分析/输出 deadlock-deepdive 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-deadlock-deepdive",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不连接数据库执行任何变更
- 不终止事务/连接（sys_terminate_backend）
- 不修改隔离级别与锁参数
- 不修改 deadlock_timeout 等配置
- 仅做日志解析与推理，产出根因与预防建议

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
