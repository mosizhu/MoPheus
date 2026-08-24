# db-kingbase-normalization-advisor

## 能力简介

对关系模型做 1NF/2NF/3NF/BCNF 审查，识别传递依赖、部分依赖与冗余字段，给出规范化拆分或适度反范式（冗余定格）的取舍方案，在写入一致性与查询性能之间取得平衡，并说明 Oracle/PostgreSQL 下实现手段一致。

## 适用场景

- 数据模型评审与冗余字段治理
- 读写性能权衡（JOIN vs 宽表）
- 历史/归档表结构优化
- 新业务建模的范式体检

## 触发话术

- "帮我看看这张表符不符合范式"
- "这个表有没有冗余，要不要拆分？"
- "订单表该不该冗余用户名字段？"
- "模型要不要反范式优化查询？"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |

## 输出示例

```json
{
  "skill": "db-kingbase-normalization-advisor",
  "safe": true,
  "result": {
    "table": "orders_bad",
    "violations": ["3NF: customer_name 传递依赖 customer_id"],
    "suggestion": "客户信息独立成 customer 表，orders 仅保留 customer_id 外键"
  }
}
```

## 安全边界

- 仅输出范式审查结论与取舍方案，不连接数据库执行 DDL
- 不修改表结构、不拆分/合并表、不迁移数据、不重建索引

## 禁用场景

- 不执行 ALTER TABLE 拆分/合并表
- 不迁移或回填数据
- 不创建物化视图/触发器
- 不重建索引

## 版本记录

- v1.0.0 (2026-08-17) 初始版本
