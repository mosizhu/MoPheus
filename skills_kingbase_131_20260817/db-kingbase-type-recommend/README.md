# db-kingbase-type-recommend

## 能力简介

依据业务语义与数据特征，推荐 Kingbase 最适字段类型（数值精度、时间带时区、文本、JSON、大对象），并给出长度/精度/字符集配置；点明与 Oracle/PostgreSQL 的类型差异，避免金额精度丢失、时区错乱、类型膨胀等反模式。

## 适用场景

- 新表字段类型决策与评审
- 存量表类型不当选型 / 类型膨胀审查
- Oracle 迁移到 Kingbase 的类型映射核对
- PostgreSQL 迁移到 Kingbase 的类型兼容性确认

## 触发话术

- "这个字段用什么类型合适？"
- "Kingbase 里金额/时间/JSON 该用什么类型？"
- "Oracle 的 NUMBER/VARCHAR2/DATE 在 Kingbase 怎么对应？"
- "帮我审查一下这张表的字段类型合不合理"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |

## 输出示例

```json
{
  "skill": "db-kingbase-type-recommend",
  "safe": true,
  "result": {
    "field": "amount",
    "recommended_type": "NUMERIC(12,2)",
    "reason": "金额需定点精度，禁止浮点",
    "oracle_mapping": "NUMBER(12,2)",
    "pg_mapping": "NUMERIC(12,2)"
  }
}
```

## 安全边界

- 仅输出类型选型建议与映射核对，不连接数据库执行 DDL
- 不修改表结构、不改字段类型、不重建索引、不迁移数据

## 禁用场景

- 不执行 ALTER TABLE ... ALTER COLUMN TYPE 改类型
- 不重建/重建索引
- 不触发数据重写（REWRITE）与表膨胀
- 不处置大对象（OID LOB）导出导入

## 版本记录

- v1.0.0 (2026-08-17) 初始版本
