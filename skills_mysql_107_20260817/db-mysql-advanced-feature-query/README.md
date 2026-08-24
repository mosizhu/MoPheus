# MySQL 8.0 高级特性查询 说明文档

## 能力简介
本技能为纯只读高级 SQL 语法参考，提供窗口函数、CTE（含递归）、JSON 函数、高级索引（函数/不可见/降序索引）的查询用法与版本兼容性说明，以及角色与权限的只读查询。不发起任何数据库写操作。

## 适用场景
- 查询窗口函数、CTE、JSON 等高级 SQL 写法示例
- 确认某特性在当前 MySQL 版本是否可用
- 查看表的索引可见性、查询用户/角色授权情况
- 获取函数索引/降序索引的语法展示参考

## 触发话术
- "MySQL 8.0 窗口函数怎么用"
- "帮我写一个 CTE 递归查询组织架构"
- "JSON 字段查询有哪些函数可用"
- "怎么查看不可见索引 / 角色的授权"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL 实例地址（host:port），仅上下文标识，不发起连接 |
| feature_type | string | 否 | | 特性类型：window/cte/json/index/role，可选 |

## 输出示例
```
窗口函数用法参考：
ROW_NUMBER() — 行号分配：ROW_NUMBER() OVER (PARTITION BY dept ORDER BY salary DESC)
RANK() / DENSE_RANK() — 排名
LEAD() / LAG() — 环比计算
SUM() OVER() — 累计和

版本兼容性：窗口函数最低版本 8.0，当前实例版本 8.0.35，完全支持。
```

## 安全边界
- 安全等级为 query（只读安全），仅做语法展示与只读查询。
- 不执行任何 DDL/DML、不授权、不升级版本，全程可追溯、无高危。

## 禁用场景
- 不执行任何 DDL（不创建函数/隐藏索引、不建表）
- 不执行 DML（不 UPDATE/DELETE 数据）
- 不进行角色授权（不执行 CREATE ROLE / GRANT / REVOKE）
- 不改事务隔离级别、不执行版本升级
- 索引写操作请使用 db-mysql-index-design，角色授权请使用安全域角色管理类技能

## 版本记录
- v1.0.0（2026-07-24）：整改为纯只读参考；删除角色授权 DDL 与索引 DDL 执行段落（分别迁安全域与 db-mysql-index-design）；safe_level 由 modify 降为 query，tags 由 db-modify 改为 db-query。
