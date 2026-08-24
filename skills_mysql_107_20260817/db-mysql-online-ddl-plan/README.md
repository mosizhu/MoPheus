# MySQL 大表在线 DDL 方案设计

## 能力简介
本技能针对大表 DDL 生成在线变更方案：pt-online-schema-change / gh-ost 工具方案、影子表方案、限速参数、外键处理、复制延迟控制与回滚策略。本技能为只读方案（query 级），不直接执行。自包含、单一职责。

## 适用场景
- 大表加列 / 改列类型 / 加索引等需在线变更的方案设计

## 触发话术
- "这张 200GB 的表加一列，给我在线 DDL 方案"
- "用 gh-ost 还是 pt-osc 改这个表"
- "大表加索引怎么控制复制延迟"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | 目标MySQL实例地址（host:port） |
| table_name | string | 是 | | 目标表名（格式：schema.table） |
| ddl_sql | string | 是 | | 待执行的DDL语句（如：ALTER TABLE ... ADD COLUMN ...） |

## 输出示例
```
表: order_db.orders (size≈210GB)
━━━━━━━━━━━━━━━━━
推荐方案: gh-ost（主库低压力）
命令:
  gh-ost --host=... --database=order_db --table=orders \
    --alter="ADD COLUMN new_col VARCHAR(50) DEFAULT NULL" \
    --throttle-control-replicas='replica:3306' --max-load=Threads_running=50 ...
回滚: 异常时放弃 cut-over，原表不受影响
注意: 仅输出方案，不直接执行
```

## 安全边界
- 本技能安全等级为 query（tags: db-ops），仅输出方案与命令步骤。
- 不直接执行 DDL 或第三方工具。

## 禁用场景
- 不直接执行任何 DDL 或第三方工具（pt-osc / gh-ost）
- 不修改表数据、不执行 DROP TABLE

## 版本记录
- v1.0.0（2026-07-24）：新建。按出厂标准化落地，单一职责「大表在线 DDL 方案设计」（query/db-ops），提供 pt-osc/gh-ost/影子表方案与回滚，不直接执行。
