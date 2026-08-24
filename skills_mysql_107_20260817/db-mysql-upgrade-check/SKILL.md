---
name: "db-mysql-upgrade-check"
description: "MySQL版本升级前置检查技能。检查版本兼容性、弃用特性、SQL模式、字符集、参数变化、驱动兼容性，输出升级评估与回退方案。禁用场景：不执行版本升级、不修改任何配置、仅只读检查与评估、不调用其他Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "target_version"
    type: "string"
    required: false
    default: "8.0"
    desc: "目标升级版本：8.0 / 8.4 / 9.0"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---
# MySQL 版本升级前置检查

## 核心能力

检查版本兼容性、已弃用/移除特性、SQL模式变化、字符集影响、参数变更、应用驱动兼容性，输出升级评估报告与回退方案。

## 适用场景

- MySQL 5.7→8.0升级评估
- MySQL 8.0→8.4 LTS升级评估
- MySQL 8.4→9.x升级评估
- 补丁升级前置检查

## 禁用场景

- 不执行版本升级
- 不修改任何配置
- 仅只读检查与评估

## 检查查询参考

### 1. 当前版本信息

```sql
-- 版本信息
SELECT VERSION();
SELECT @@version, @@version_comment, @@version_compile_os;

-- 版本兼容性级别
SELECT @@innodb_version;
SELECT @@license;

-- 安装的插件
SELECT PLUGIN_NAME, PLUGIN_VERSION, PLUGIN_STATUS
FROM information_schema.PLUGINS
WHERE PLUGIN_STATUS = 'ACTIVE';
```

### 2. 弃用特性检查

```sql
-- SQL模式检查（8.0默认模式变化）
SELECT @@sql_mode;
-- 8.0移除了: NO_AUTO_CREATE_USER
-- 8.0新增默认: STRICT_TRANS_TABLES, ERROR_FOR_DIVISION_BY_ZERO

-- 字符集检查
SELECT @@character_set_server, @@collation_server;
-- 8.0默认: utf8mb4, utf8mb4_0900_ai_ci
-- 5.7默认: latin1, latin1_swedish_ci

-- 认证插件检查
SELECT user, host, plugin FROM mysql.user;
-- 8.0默认: caching_sha2_password
-- 5.7默认: mysql_native_password
```

### 3. 参数变更检查

```sql
-- 8.0移除的参数
SHOW VARIABLES LIKE 'innodb_file_format';
SHOW VARIABLES LIKE 'innodb_large_prefix';
SHOW VARIABLES LIKE 'query_cache%';
-- 8.0移除了query cache

-- 8.0新增的参数（升级后需关注）
SHOW VARIABLES LIKE 'innodb_dedicated_server';
SHOW VARIABLES LIKE '%caching_sha2%';
SHOW VARIABLES LIKE '%component%';

-- 8.4变化的参数
SHOW VARIABLES LIKE 'innodb_buffer_pool_size';
-- 8.4: innodb_buffer_pool_size变为动态参数
```

### 4. 系统表升级检查

```sql
-- 数据字典版本
SELECT TABLE_SCHEMA, TABLE_NAME
FROM information_schema.TABLES
WHERE TABLE_SCHEMA IN ('mysql','information_schema','performance_schema','sys')
ORDER BY TABLE_SCHEMA, TABLE_NAME;

-- 检查是否有5.7格式系统表
SELECT TABLE_SCHEMA, TABLE_NAME, ENGINE
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = 'mysql' AND ENGINE = 'MyISAM';
-- 8.0要求所有系统表为InnoDB
```

### 5. 应用兼容性检查

```sql
-- 检查保留字变更
-- 8.0新增保留字: CUBE, CUME_DIST, DENSE_RANK, EMPTY, EXCEPT, FIRST_VALUE, etc.
-- 检查SQL中使用保留字作为标识符

-- 检查GROUP BY隐式排序
-- 8.0不再支持GROUP BY的隐式ASC/DESC排序

-- 检查SQL中的兼容性问题
SELECT * FROM sys.schema_unused_indexes;
SELECT * FROM sys.statements_with_full_table_scans;
```

## 升级评估矩阵

| 检查项 | 5.7→8.0 | 8.0→8.4 | 8.4→9.x | 风险等级 |
|--------|---------|---------|---------|---------|
| SQL模式 | 高风险 | 低风险 | 中风险 | 高 |
| 字符集 | 高风险 | 低风险 | 低风险 | 高 |
| 认证插件 | 高风险 | 低风险 | 低风险 | 高 |
| 系统表 | 高风险 | 无需 | 无需 | 高 |
| 弃用参数 | 中风险 | 低风险 | 低风险 | 中 |
| 保留字 | 中风险 | 低风险 | 中风险 | 中 |
| 驱动兼容 | 高风险 | 低风险 | 中风险 | 高 |

## 回退方案

```bash
# 1. 升级前完整备份
# xtrabackup --backup --target-dir=/backup/pre_upgrade_$(date +%Y%m%d)

# 2. 保留旧版本二进制文件
# cp -r /usr/local/mysql /usr/local/mysql_old

# 3. 保留配置文件
# cp /etc/my.cnf /etc/my.cnf.pre_upgrade

# 4. 回退步骤
# a. 停止MySQL 8.0: systemctl stop mysqld
# b. 恢复数据: xtrabackup --copy-back --target-dir=/backup/pre_upgrade
# c. 恢复配置: cp /etc/my.cnf.pre_upgrade /etc/my.cnf
# d. 启动旧版本: /usr/local/mysql_old/bin/mysqld_safe &
# e. 验证: mysql -u root -p -e "SELECT VERSION();"
```
