# MySQL 表结构查询与小表 INSTANT DDL

## 能力简介
本技能用于探查 MySQL 表结构与索引信息，并提供小表 INSTANT DDL 变更能力：查看表结构/建表语句、查询索引、检查 INSTANT/INPLACE 算法适用性、查询表分区与碎片情况，以及小表 INSTANT 加列/删列、列属性轻量调整等可控变更。所有变更前有检查清单、后有验证、可追溯可回滚。本技能为可控轻量变更，自包含、单一职责。

## 适用场景
- 查看表结构与完整建表语句
- 检查索引信息与可见性
- 查询 INSTANT/INPLACE 算法适用性
- 查询表分区与碎片情况
- DDL 风险评估只读参考
- 小表 INSTANT DDL 执行、列属性轻量调整

## 触发话术
- "帮我看一下 user 表的表结构和建表语句"
- "查一下这张表有哪些索引"
- "这张表支持 INSTANT DDL 吗"
- "检查一下 orders 表的碎片情况"
- "给这张小表加一列"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| schema_name | string | 否 | | 目标数据库名（可选） |
| table_name | string | 否 | | 目标表名（可选） |

## 输出示例
```
表结构查询结果：
  - 目标表: db_order.orders
  - 列数: 12
  - 索引: PRIMARY, uk_order_no, idx_status_created
  - INSTANT支持: 是（当前行版本数: 3/64）
  - 表大小: 5.2GB, 碎片率: 12.30%
  - 风险评估: 添加列可评估INSTANT；大表DDL/索引创建请走 online-ddl-plan / index-design
```

## 安全边界
- 本技能安全等级为 modify（tags: db-modify），仅执行小表 INSTANT DDL 与列属性调整等可控轻量变更。
- 变更前有检查清单、后有验证、可追溯可回滚，不涉及实例下线等高危操作。

## 禁用场景
- 不执行 DROP TABLE/DATABASE 等高危操作
- 不执行大表 DDL（须评估 gh-ost/pt-osc，由 online-ddl-plan 负责）
- 不添加索引（索引创建归 db-mysql-index-design 唯一 owner）

## 版本记录
- v1.0.0（2026-07-24）：按出厂标准化整改，tags 改为 db-modify（保持 modify）；裁剪「索引添加」段落（交 db-mysql-index-design 唯一 owner），保留列 INSTANT DDL 与列属性调整；收敛 description，补齐 frontmatter 与 README 8 模块。
