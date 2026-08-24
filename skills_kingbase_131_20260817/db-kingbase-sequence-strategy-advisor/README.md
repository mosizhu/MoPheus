# db-kingbase-sequence-strategy-advisor

## 能力简介

在 Kingbase 中为主键选型 IDENTITY / SEQUENCE / SERIAL / UUID / 雪花 ID，比较连续性、并发、分布式与迁移兼容性，给出自增列缓存、缓存空洞、逻辑复制跳号、跨节点唯一等设计要点，并点明与 Oracle/PostgreSQL 差异。

## 适用场景

- 新表主键生成策略设计
- 分布式 / 多写场景主键选型
- Oracle 迁移到 Kingbase 的序列（SEQUENCE/NEXTVAL）适配
- ID 空洞、序列争用、逻辑复制跳号调优

## 触发话术

- "主键用自增还是 UUID 好？"
- "Kingbase 里 IDENTITY 和 SEQUENCE 怎么选？"
- "分布式多节点主键怎么保证不重复？"
- "Oracle 的序列迁移到 Kingbase 怎么对应？"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |

## 输出示例

```json
{
  "skill": "db-kingbase-sequence-strategy-advisor",
  "safe": true,
  "result": {
    "table": "orders",
    "recommend": "BIGINT GENERATED ALWAYS AS IDENTITY (CACHE 100)",
    "distributed": "单库 OK；多写改用 UUID/雪花"
  }
}
```

## 安全边界

- 仅输出主键生成策略建议，不连接数据库执行 DDL
- 不建表/改列、不创建/修改序列、不分配 sequence、不迁移数据

## 禁用场景

- 不执行 CREATE SEQUENCE / ALTER SEQUENCE
- 不修改 IDENTITY 选项
- 不分配或重置序列值
- 不处置逻辑复制序列同步

## 版本记录

- v1.0.0 (2026-08-17) 初始版本
