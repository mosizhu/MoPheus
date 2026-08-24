# db-kingbase-sql-hint-advisor

## 能力简介

Kingbase 优化器提示（Hint）使用建议技能。核心能力：针对执行计划选错的 SQL，给出 Kingbase 原生 Hint 语法（IndexScan/SeqScan/HashJoin/Leading 等）或 enable_* GUC 改写建议，解读 Hint 是否生效。

## 适用场景

- 统计信息过期/缺失导致计划临时抖动，急需稳定计划
- 优化器在等价计划间选错（如该走索引却走全表）
- 排查不同连接顺序/连接方式对性能的影响
- 作为 ANALYZE / 建索引前的临时止血手段

## 触发话术

- "这条 SQL 计划选错了，给个 Hint 稳定一下"
- "怎么强制走索引 / 强制 Hash Join？"
- "Kingbase 的 Hint 怎么写，和 Oracle 一样吗？"
- "enable_seqscan 怎么临时关掉验证？"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | 端口 |

## 输出示例

```json
{
  "skill": "db-kingbase-sql-hint-advisor",
  "safe": true,
  "result": "结构化输出（问题定位、推荐 Hint/GUC、验证方法、Oracle/PG 差异、根治建议）"
}
```

## 安全边界

- 仅输出分析/建议，不实际执行变更或高危操作，不修改 SQL 定义、不修改实例参数

## 禁用场景

- 不修改 SQL 定义、不修改实例参数、不执行任何写操作、不赋予超级权限

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
