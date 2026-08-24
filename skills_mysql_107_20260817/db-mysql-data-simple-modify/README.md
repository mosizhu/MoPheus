# MySQL 安全数据订正

## 能力简介
本技能提供 MySQL 数据的安全查询、数据分布探查、聚合统计、变更影响范围预估，以及安全 UPSERT 执行、批量 UPDATE（带 WHERE+LIMIT）、安全批量 DELETE（带 WHERE+LIMIT）等轻量订正能力。所有变更前有检查清单、先查询影响范围、分批执行、变更后验证数据一致性。本技能为可控轻量变更，自包含、单一职责。

## 适用场景
- 查看与核对业务数据
- 探查数据分布与取值构成
- 通过 SELECT 预估 UPDATE/DELETE 潜在影响行数（不实际变更）
- 安全 UPSERT 执行、批量 UPDATE（带 WHERE+LIMIT）、安全批量 DELETE（带 WHERE+LIMIT）

## 触发话术
- "帮我查一下这张表最近7天的数据"
- "预估一下这个条件的更新会涉及多少行"
- "看看某个字段的取值分布"
- "执行这个 UPSERT 操作"
- "分批更新这些记录"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| schema_name | string | 否 | | 目标数据库名（可选） |
| table_name | string | 否 | | 目标表名（可选） |
| sql_text | string | 否 | | 待执行的只读查询或待预估的WHERE条件（可选） |

## 输出示例
```
数据查询结果：
- 目标表：mydb.orders
- 返回行数：100 行（已 LIMIT 100）
- 样例：id=1001 status='paid' amount=299.00

变更影响预估：
- 条件：status='pending' AND created_at<'2024-01-01'
- 预估影响行数：15,230 行
- 建议：如确需变更，请由人工分批执行并开启事务便于回滚
```

## 安全边界
- 本技能安全等级为 modify（tags: db-modify），仅执行可控轻量数据变更。
- 变更前有检查清单、后有验证、可追溯可回滚，不涉及表结构销毁、实例下线等高危操作。

## 禁用场景
- 不执行 TRUNCATE/DROP 等破坏性操作
- 不修改表结构、索引、会话或全局配置
- 不执行 KILL、GRANT 等高危指令
- DELETE 操作前必须先备份且必带 WHERE+LIMIT

## 版本记录
- v1.0.0（2026-07-24）：按出厂标准化整改，tags 改为 db-modify（保持 modify）；收敛 description 为「安全数据订正」，补齐 frontmatter 必填字段与 README 8 模块；补充 DELETE 回滚思路。
