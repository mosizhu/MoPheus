# MySQL从库重建方案生成 说明文档

## 能力简介
本技能为方案/命令生成类技能（query 级），用于生成 MySQL 从库重建方案，覆盖从库数据损坏或复制无法修复场景，产出通过 CLONE INSTANCE 或 xtrabackup 物理恢复、重建复制及 MGR 重加入的步骤。仅产出重建方案与命令，不直接执行。

## 适用场景
- 从库数据损坏或复制无法修复，需要重建。
- 生成基于 CLONE INSTANCE 或 xtrabackup 的恢复方案。
- 重建复制或从库重加入 MGR 集群的步骤规划。

## 触发话术
- "从库数据坏了，给我重建方案"
- "用 CLONE INSTANCE 重建从库需要哪些步骤"
- "xtrabackup 恢复后怎么重建复制"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| replica_host | string | 是 | | 待重建从库地址（host:port） |
| source_host | string | 是 | | 数据来源地址（host:port，主库/健康从库/备份源） |

## 输出示例
```
[方式] CLONE INSTANCE（8.0 同版本）
[前置] 网络连通 / clone 账号权限 / 磁盘空间
[恢复] 创建 clone_user → SET clone_valid_donor_list → CLONE INSTANCE FROM
[重建复制] CHANGE REPLICATION SOURCE ... AUTO_POSITION=1 → START REPLICA
[验证] SHOW REPLICA STATUS\G → 追平
```

## 安全边界
- 本技能安全等级为 query（只读安全），仅生成方案与命令，不执行任何变更。
- 不执行克隆/物理恢复、不重建实例、不删除数据、不修改主库。
- 异常时返回友好提示，不暴露原始报错栈，方案可审计、可回退。

## 禁用场景
- 不实际执行 CLONE INSTANCE / xtrabackup 恢复。
- 不重建实例、不删除数据、不修改主库。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：新建。query + db-ops，从库重建方案生成（不执行）。
