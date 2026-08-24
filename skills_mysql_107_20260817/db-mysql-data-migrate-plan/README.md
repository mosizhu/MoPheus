# MySQL 大批量数据迁移 / 订正方案设计

## 能力简介
本技能针对跨实例大批量数据迁移或订正生成方案：分批策略、传输方式（mysqldump/INSERT...SELECT/pt-archiver）、一致性校验（pt-table-checksum/checksum 对比）、失败回滚与割接步骤。本技能为只读方案（query 级），不直接执行。自包含、单一职责。

## 适用场景
- 跨实例大表迁移
- 历史数据归档
- 批量数据订正方案设计

## 触发话术
- "把 A 实例的 order 表迁到 B 实例，给个方案"
- "5000 万行的表怎么分批迁移"
- "跨实例订正数据怎么保证一致"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| src_instance | string | 是 | | 源MySQL实例地址（host:port） |
| dst_instance | string | 是 | | 目标MySQL实例地址（host:port） |
| table_name | string | 是 | | 目标表名（格式：schema.table） |

## 输出示例
```
源: src:3306 → 目标: dst:3306, 表: order_db.orders (size≈210GB)
━━━━━━━━━━━━━━━━━
推荐方案: pt-archiver 分批（--limit 1000 --commit-each）
一致性校验: pt-table-checksum / CHECKSUM TABLE 双侧对比
回滚: 迁移前全量备份源端，校验一致前不删源数据，断点续传
注意: 仅输出方案，不直接执行
```

## 安全边界
- 本技能安全等级为 query（tags: db-ops），仅输出方案与步骤。
- 不直接执行数据迁移/订正。

## 禁用场景
- 不直接执行数据迁移/订正（mysqldump/INSERT SELECT/pt-archiver）
- 不修改源端结构
- 不删除源数据

## 版本记录
- v1.0.0（2026-07-24）：新建。按出厂标准化落地，单一职责「大批量数据迁移/订正方案设计」（query/db-ops），覆盖跨实例、分批、一致性校验、回滚，不直接执行。
