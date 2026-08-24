---
name: "db-mysql-version-upgrade-plan"
description: "MySQL版本升级与迁移策略顾问技能。核心能力：基于当前与目标版本（5.7→8.0→8.4）给出升级评估、前置兼容性只读检查清单、数据字典升级影响分析、回滚方案与执行runbook。适用场景：用户规划MySQL大版本升级、评估5.7到8.0或8.0到8.4迁移、需要升级前只读检查与回滚预案时触发。禁用场景：本技能为只读顾问，不直接执行任何升级、数据字典变更或实例操作，仅产出命令、步骤与检查清单。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port），用于只读采集当前版本与兼容性信息"
  - name: "current_version"
    type: "string"
    required: false
    default: ""
    desc: "当前版本（如5.7.44/8.0.35），留空则由技能从实例采集"
  - name: "target_version"
    type: "string"
    required: false
    default: ""
    desc: "目标版本（如8.0.36/8.4.0），留空则按升级路径推荐"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 版本升级与迁移策略顾问

本技能为 MySQL 大版本升级（5.7→8.0→8.4）提供只读顾问能力，输出升级评估、兼容性检查清单、数据字典升级影响、回滚方案与执行 runbook，不直接执行任何升级或实例变更。轻量化、通用化、不依赖其他 Skill。

## 核心能力
- 评估版本升级路径与兼容性风险，产出升级前只读检查清单与回滚预案
- 给出数据字典升级（mysql 系统库 / 系统表）影响分析与分步执行 runbook

## 适用场景
- 规划 5.7 → 8.0、8.0 → 8.4 升级
- 升级前兼容性只读评估
- 需要升级回滚方案与执行步骤

## 禁用场景 / 安全边界
- 不执行任何升级、降级、实例启停或数据字典变更
- 不调用其他 Skill，低耦合、自包含
- 仅按需手动触发，输出命令与步骤供人工执行

## 执行逻辑（轻量化步骤）
1. 采集当前版本与关键兼容项（只读）
   - `SELECT VERSION();`
   - `SHOW VARIABLES LIKE 'innodb_version';`
   - 检查认证插件：`SELECT user,host,plugin FROM mysql.user;`
   - 检查已弃用特性：`SHOW VARIABLES LIKE 'sql_mode';`
   - 检查表兼容性：`CHECK TABLE ... FOR UPGRADE;`（只读）
2. 比对升级路径兼容矩阵（见下方）
3. 生成升级前检查清单 + 回滚方案 + runbook

## 版本升级兼容矩阵（只读参考）

| 路径 | 关键变更 | 前置动作 |
|------|---------|---------|
| 5.7→8.0 | 默认认证 caching_sha2_password、移除 query_cache、数据字典重建、utf8mb4 默认 | 复核插件/sql_mode/废弃语法；mysql_upgrade 或自动 DDL 升级 |
| 8.0→8.4 | 默认 CHARACTER SET 调整、复制/克隆增强、废弃项清理 | 复核 release notes 不兼容项；小版本平滑 |
| 8.0.x→8.0.y | 通常平滑，关注安全补丁 | 核对 release notes |

## 升级前只读检查清单（输出项）
- 认证插件兼容性（mysql_native_password vs caching_sha2_password）
- 已移除特性（query_cache、部分 sql_mode）
- 表与分区兼容性（CHECK TABLE ... FOR UPGRADE）
- 存储引擎与字符集（utf8mb4 就绪）
- 备份与可回滚点确认（逻辑+物理备份）
- 复制拓扑升级顺序（先副本后主库 / MGR 滚动）

## 回滚方案（输出项）
- 逻辑：保留升级前全量备份与 binlog，异常时按时间点恢复
- 物理：保留原数据目录快照/克隆，异常回挂
- 复制：先回退副本再评估主库，避免脑裂

## 输出格式
```
=== MySQL 版本升级策略 ===
当前版本 / 目标版本: 5.7.44 → 8.0.36
升级路径: 5.7 → 8.0 (大版本)
兼容性风险: [高/中/低] 明细...
升级前检查清单:
  1. ...
  2. ...
数据字典影响: ...
回滚方案: ...
执行 runbook (命令与步骤, 由DBA操作):
  # 1. 备份
  # 2. 只读检查
  # 3. 执行升级
  # 4. 验证
```

## 异常处理
- 采集失败返回结构化错误（连接/权限），不暴露原始堆栈
- 版本信息缺失时提示补充 current_version/target_version
