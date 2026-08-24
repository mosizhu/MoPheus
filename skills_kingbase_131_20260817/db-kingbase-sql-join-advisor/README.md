# db-kingbase-sql-join-advisor

## 能力简介

Kingbase 连接方式选择建议技能。核心能力：基于 EXPLAIN 解读 Nested Loop / Hash Join / Merge Join 三类连接方法的适用条件，结合数据量、连接键索引、work_mem 给出连接方式优化与改写建议。

## 适用场景

- 大表 JOIN 慢、连接方法选错
- Hash Join 出现多 Batch（work_mem 不足）
- Merge Join 因无序数据产生额外 Sort 开销
- 小表驱动大表但走了 Hash Join

## 触发话术

- "这两张大表关联很慢，该用哪种 Join？"
- "Hash Join 出现 Batches 溢出怎么处理？"
- "Merge Join 为什么前面多了一次 Sort？"
- "帮我分析连接方法 / 连接顺序是否最优"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | 端口 |

## 输出示例

```json
{
  "skill": "db-kingbase-sql-join-advisor",
  "safe": true,
  "result": "结构化输出（连接方法解读、代价与瓶颈、最优连接建议、索引/排序/work_mem 建议、Oracle/PG 差异）"
}
```

## 安全边界

- 仅输出分析/建议，不实际执行变更或高危操作，不修改参数、不创建索引

## 禁用场景

- 不修改参数、不创建索引、不执行任何写操作、不赋予超级权限

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
