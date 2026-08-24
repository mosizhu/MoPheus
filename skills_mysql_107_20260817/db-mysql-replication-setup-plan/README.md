# MySQL主从复制搭建方案生成 说明文档

## 能力简介
本技能为方案/命令生成类技能（query 级），用于生成 MySQL 主从复制（异步/半同步）搭建的标准化命令序列，包含复制账号创建、CHANGE REPLICATION SOURCE（8.0）/CHANGE MASTER TO（5.7）主从关联、START REPLICA 启动及前置检查清单。仅产出方案与命令，不直接执行。

## 适用场景
- 规划在主库与从库之间搭建主从复制。
- 选择异步或半同步复制模式并生成标准化命令。
- 需要可审计、可回退的复制部署步骤。

## 触发话术
- "帮我生成一套 MySQL 主从复制搭建命令"
- "配置半同步复制需要哪些步骤"
- "生成从库接入主库的 CHANGE REPLICATION SOURCE 命令"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| source_host | string | 是 | | 主库地址（host:port） |
| replica_host | string | 是 | | 从库地址（host:port） |
| semi_sync | boolean | 否 | false | 是否启用半同步复制（true=半同步，false=异步） |

## 输出示例
```
[复制模式] 半同步
[前置检查]
  - 主库 log_bin=ON, gtid_mode=ON, server_id 唯一
  - 从库 server_id 唯一且非 0
[复制账号] CREATE USER 'repl'@'...' ...; GRANT REPLICATION SLAVE, REPLICATION CLIENT ...;
[主从关联] CHANGE REPLICATION SOURCE TO SOURCE_HOST='...', SOURCE_AUTO_POSITION=1;
[半同步] INSTALL PLUGIN rpl_semi_sync_... ; SET GLOBAL rpl_semi_sync_*_enabled=1;
[启动验证] START REPLICA; SHOW REPLICA STATUS\G
```

## 安全边界
- 本技能安全等级为 query（只读安全），仅生成方案与命令，不执行任何变更。
- 不创建真实账号、不修改实例配置、不启动复制线程。
- 异常时返回友好提示，不暴露原始报错栈，方案可审计、可回退。

## 禁用场景
- 不实际执行复制搭建、不创建真实复制账号。
- 不修改线上实例配置、不写入 my.cnf。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：新建。query + db-ops，主从复制搭建方案生成（不执行）。
