---
name: "db-mysql-resource-limit"
description: "MySQL资源限制管理技能。用户级连接数限制、内存配额、CPU资源控制、存储限制，含回滚方案。禁用场景：不修改全局max_connections（归config-tune）、不终止已有连接、仅限用户级资源限制、不调用其他Skill。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "action"
    type: "string"
    required: true
    default: ""
    desc: "操作类型：show（查看）/set_user_conn（用户级连接限制）/set_query_timeout（查询超时）/set_resource_group（资源组）"
  - name: "username"
    type: "string"
    required: false
    default: ""
    desc: "目标用户名"
  - name: "host_pattern"
    type: "string"
    required: false
    default: ""
    desc: "目标用户host匹配（如192.168.1.%）"
  - name: "max_user_connections"
    type: "integer"
    required: false
    default: "0"
    desc: "用户最大连接数（0表示不限制）"
  - name: "max_execution_time"
    type: "integer"
    required: false
    default: "0"
    desc: "单查询最大执行时间（毫秒，0表示不限制）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-17"
---
# MySQL 资源限制管理

## 核心能力

用户级连接数限制（MAX_USER_CONNECTIONS）、全局连接数限制、内存使用限制、查询资源控制（MAX_EXECUTION_TIME）、存储配额管理，含回滚方案。

## 适用场景

- 多租户资源隔离
- 用户级资源配额
- 性能限流
- 异常账号资源限制

## 禁用场景

- 不修改全局max_connections（归config-tune）
- 不终止已有连接
- 仅限用户级资源限制

## 操作参考

### 1. 用户级连接数限制

```sql
-- 查看当前用户连接限制
SELECT user, host, max_questions, max_updates, max_connections, max_user_connections
FROM mysql.user
WHERE user NOT IN ('mysql.sys','mysql.session','mysql.infoschema');

-- 设置用户级连接限制
ALTER USER 'app_user'@'192.168.1.%' WITH MAX_USER_CONNECTIONS 50;

-- 设置多项限制
ALTER USER 'app_user'@'192.168.1.%'
  WITH MAX_QUERIES_PER_HOUR 10000
       MAX_UPDATES_PER_HOUR 5000
       MAX_CONNECTIONS_PER_HOUR 100
       MAX_USER_CONNECTIONS 50;

-- 回滚: ALTER USER 'app_user'@'192.168.1.%' WITH MAX_USER_CONNECTIONS 0;
```

### 2. 查询资源控制

```sql
-- 设置最大执行时间（毫秒）
SET GLOBAL MAX_EXECUTION_TIME = 30000;  -- 30秒

-- 会话级设置
SET SESSION MAX_EXECUTION_TIME = 60000;  -- 60秒

-- 查看当前设置
SHOW VARIABLES LIKE 'max_execution_time';

-- 回滚: SET GLOBAL MAX_EXECUTION_TIME = 0;
```

### 3. 内存资源限制

```sql
-- 查看内存使用
SELECT user, host,
       SUM(CURRENT_NUMBER_OF_BYTES_USED) as memory_bytes,
       ROUND(SUM(CURRENT_NUMBER_OF_BYTES_USED)/1024/1024, 2) as memory_mb
FROM performance_schema.memory_summary_by_account_by_event_name
GROUP BY user, host
ORDER BY memory_bytes DESC;

-- 查看全局内存配置
SHOW VARIABLES LIKE 'innodb_buffer_pool_size';
SHOW VARIABLES LIKE 'key_buffer_size';
SHOW VARIABLES LIKE 'tmp_table_size';
SHOW VARIABLES LIKE 'max_heap_table_size';
SHOW VARIABLES LIKE 'sort_buffer_size';
SHOW VARIABLES LIKE 'read_buffer_size';
SHOW VARIABLES LIKE 'join_buffer_size';
```

### 4. 存储配额管理

```sql
-- 查看各库大小
SELECT table_schema,
       ROUND(SUM(data_length+index_length)/1024/1024, 2) as size_mb
FROM information_schema.TABLES
GROUP BY table_schema
ORDER BY size_mb DESC;

-- 查看表配额（通过触发器或Resource Group实现）
-- MySQL 8.0+: 使用Resource Group控制CPU
SELECT * FROM information_schema.RESOURCE_GROUPS;

-- 创建资源组
CREATE RESOURCE GROUP batch_app
  TYPE = USER
  VCPU = 0-3
  THREAD_PRIORITY = 10;

-- 将用户绑定到资源组
SET RESOURCE GROUP batch_app;

-- 回滚: DROP RESOURCE GROUP batch_app;
```

## 资源限制建议矩阵

| 用户类型 | MAX_USER_CONNECTIONS | MAX_QUERIES_PER_HOUR | MAX_EXECUTION_TIME | 说明 |
|---------|---------------------|---------------------|-------------------|------|
| 核心应用 | 100 | 100000 | 30000 | 高配额 |
| 普通应用 | 50 | 50000 | 60000 | 标准配额 |
| 报表系统 | 20 | 10000 | 300000 | 低连接长查询 |
| 临时账号 | 10 | 5000 | 30000 | 严格限制 |
| 只读账号 | 30 | 20000 | 60000 | 中等配额 |
