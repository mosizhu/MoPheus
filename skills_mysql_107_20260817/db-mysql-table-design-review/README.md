# MySQL 单表结构设计评审 说明文档

## 能力简介
评审或设计单表结构，覆盖字段类型选型（INT/BIGINT、VARCHAR/CHAR、DECIMAL 精度、DATETIME/TIMESTAMP、JSON）、范式与反范式取舍、主键策略（自增/UUID/雪花）、索引策略（主键/二级/联合索引最左前缀）建议，并输出优化建议草案。仅产出评审结论，不执行写操作。

## 适用场景
- 新建表结构评审、上线前表设计把关；
- 存量表性能/存储问题排查、字段类型优化咨询；
- 索引设计建议。

## 触发话术
- "帮我评审一下这张表的设计"
- "这个表字段类型选得合不合理"
- "给这张表提一些索引优化建议"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| table_name | string | 是 | | 待评审的表名（可含 schema，如 order_db.t_order） |

## 输出示例
```
=== 表结构评审：order_db.t_order ===
[高] status 用 INT 存储枚举，建议 TINYINT UNSIGNED（节省空间）
[中] idx_user_status 含低选择性列 status，建议调整联合索引顺序
[低] created_at 缺失 COMMENT，建议补全
=== 优化后 DDL 草案（建议，不执行） ===
ALTER TABLE t_order MODIFY COLUMN status TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '状态';
=== 评审结论 ===
范式：3NF；主键：自增BIGINT；索引建议：保留idx_user(user_id)，重建idx_user_status。
```

## 安全边界
- 安全等级 query：仅读取元数据并产出评审结论与优化建议草案；
- 不连接数据库执行 ALTER 等写操作，不修改任何表结构或数据。

## 禁用场景
- 不连接数据库执行 ALTER 等写操作；
- 不执行在线 DDL、不修改任何表结构或数据；
- 分库分表方案不在本技能范围内。

## 版本记录
- v1.0.0（2026-07-24）：初始化出厂预置技能。
