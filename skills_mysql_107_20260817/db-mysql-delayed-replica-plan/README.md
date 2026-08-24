# MySQL 延迟从库搭建方案生成 说明文档

## 能力简介
配置延迟复制（delayed replica），使从库滞后主库指定秒数（SOURCE_DELAY / MASTER_DELAY）后再应用事务，作为误删、误改、误 DROP 等人为失误的快速回滚兜底。生成复制账号创建、主从关联含延迟参数、启动复制的标准命令序列，并给出误操作后从延迟从库提取/恢复数据的标准动作。轻量化、通用化、自包含，仅产出方案与命令，不直接执行。

## 适用场景
- 搭建延迟复制从库，防御误 DELETE / UPDATE / DROP 等人为失误，提供快速回滚兜底。
- 配置主从延迟窗口（误操作发现窗口）。
- 规划误操作后从延迟从库定点提取数据（相比全量 PITR 恢复更快）。

## 触发话术
- "帮我搭一个延迟从库，防误删数据"
- "MySQL 怎么配置主从延迟（delayed replica）"
- "误删了表，能不能从延迟从库恢复"
- "配置从库滞后主库 1 小时"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| source_host | string | 是 | | 主库地址（host:port） |
| replica_host | string | 是 | | 延迟从库地址（host:port） |
| delay_seconds | integer | 否 | 3600 | 延迟秒数（如 3600=滞后1小时，建议按业务误操作发现窗口设定） |

## 输出示例
```
=== 延迟从库搭建方案 ===
主库: 10.0.1.1:3306  延迟从库: 10.0.9.2:3306  延迟窗口: 3600 秒
前置检查: log_bin=ON, gtid_mode=ON, server_id 唯一
复制账号: repl@replica_ip (REPLICATION SLAVE, REPLICATION CLIENT)
关联命令: CHANGE REPLICATION SOURCE TO ... SOURCE_DELAY=3600
启动: START REPLICA
验证: SHOW REPLICA STATUS -> SQL_Delay=3600, SQL_Remaining_Delay 递减
误操作恢复: STOP REPLICA 冻结 -> mysqldump 导出 -> 回写主库 -> START REPLICA
```

## 安全边界
- 本技能安全等级为 query，仅生成方案与命令，不执行任何复制搭建、不创建真实账号、不启动复制线程。
- 不修改线上实例配置（不执行 SET / SET PERSIST / my.cnf 写入）。
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用。

## 禁用场景
- 不实际执行复制搭建、不创建真实复制账号、不启动复制线程。
- 不修改线上实例配置（含复制参数、server_id、GTID 开关等）。
- 不调用其他 Skill，仅按需手动触发，仅产出方案与命令步骤。

## 版本记录
- 2026-08-17 初版：新增延迟从库搭建方案生成，补齐企业级容灾中「误操作快速兜底」能力空白（延迟状态监控由 db-mysql-replica-delay-check 负责，本技能聚焦延迟从库的搭建与恢复动作）。
