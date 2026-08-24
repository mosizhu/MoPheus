---


name: "db-dm-resource-limit"
description: "达梦资源限制与配额管理技能（可控轻量变更）。核心能力：连接数限制、内存配额配置、CPU资源控制、Profile资源限制管理，自动记录原值与回滚语句。适用场景：多租户资源隔离、用户级资源配额、性能限流。禁用场景：不修改全局核心资源参数、不终止已有连接。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址（host:port）"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: 2026-08-15
---
# 达梦 资源限制与配额管理

管理达梦数据库用户级资源限制，包括连接数、内存、CPU配额与Profile资源限制。

## 核心能力
- 用户级连接数限制（ALTER PROFILE SESSIONS_PER_USER）
- 内存配额配置与表空间配额
- CPU资源控制（通过Profile）
- Profile资源限制管理（CREATE/ALTER PROFILE）
- 自动记录原值与回滚语句
- 变更前检查清单与回滚方案

## 适用场景
- 多租户资源隔离
- 用户级资源配额管理
- 性能限流与连接控制
- 资源争用治理

## 禁用场景
- 不修改全局核心资源参数（MEMORY_POOL等）
- 不终止已有连接
- 不修改认证与安全配置
- 仅限用户级资源限制微调，可回滚

## 操作模板

```sql
-- ========== 1. 当前资源限制查看 ==========
-- Profile资源限制
SELECT PROFILE, RESOURCE_NAME, LIMIT
  FROM DBA_PROFILES
 WHERE RESOURCE_TYPE = 'KERNEL'
 ORDER BY PROFILE, RESOURCE_NAME;

-- 用户Profile分配
SELECT USERNAME, PROFILE, ACCOUNT_STATUS
  FROM DBA_USERS
 ORDER BY USERNAME;

-- 当前连接数
SELECT USERNAME, COUNT(*) AS CUR_SESSIONS
  FROM V$SESSIONS
 WHERE USERNAME IS NOT NULL
 GROUP BY USERNAME
 ORDER BY CUR_SESSIONS DESC;

-- 系统最大连接数
SELECT SF_GET_PARA_VALUE(1,'MAX_SESSIONS') AS MAX_SESSIONS;

-- ========== 2. 连接数限制变更 ==========
-- 查看当前Profile的连接限制
SELECT PROFILE, LIMIT
  FROM DBA_PROFILES
 WHERE RESOURCE_NAME = 'SESSIONS_PER_USER';

-- 变更: 设置用户最大连接数
-- ALTER PROFILE DEFAULT LIMIT SESSIONS_PER_USER 100;
-- 记录原值: DEFAULT 之前为 UNLIMITED

-- ========== 3. CPU资源限制 ==========
-- 查看当前CPU限制
SELECT PROFILE, LIMIT
  FROM DBA_PROFILES
 WHERE RESOURCE_NAME = 'CPU_PER_SESSION';

-- 变更: 设置会话CPU限制
-- ALTER PROFILE DEFAULT LIMIT CPU_PER_SESSION 10000;
-- 回滚: ALTER PROFILE DEFAULT LIMIT CPU_PER_SESSION UNLIMITED;

-- ========== 4. 内存资源限制 ==========
-- 查看SGA/PGA使用
SELECT NAME, VALUE
  FROM V$SGA;

-- 查看各用户内存使用
SELECT USERNAME, SUM(PGA_MEM) AS PGA_USAGE
  FROM V$SESSIONS
 WHERE USERNAME IS NOT NULL
 GROUP BY USERNAME
 ORDER BY PGA_USAGE DESC;

-- ========== 5. 表空间配额管理 ==========
-- 查看用户表空间配额
SELECT USERNAME, TABLESPACE_NAME, BYTES, MAX_BYTES
  FROM DBA_TS_QUOTAS
 ORDER BY USERNAME;

-- 变更: 设置表空间配额
-- ALTER USER &username QUOTA 10G ON &tablespace;
-- 回滚: ALTER USER &username QUOTA UNLIMITED ON &tablespace;

-- ========== 6. 创建自定义Profile ==========
-- 创建资源限制Profile
-- CREATE PROFILE APP_PROFILE LIMIT
--   SESSIONS_PER_USER 50
--   CPU_PER_SESSION 10000
--   CPU_PER_CALL 2000
--   CONNECT_TIME 60
--   IDLE_TIME 15
--   LOGICAL_READS_PER_SESSION 100000
--   LOGICAL_READS_PER_CALL 10000;

-- 分配Profile给用户
-- ALTER USER &username PROFILE APP_PROFILE;
-- 回滚: ALTER USER &username PROFILE DEFAULT;

-- ========== 7. 变更记录与回滚 ==========
-- 变更前检查清单:
-- 1. 确认目标用户存在
-- 2. 记录当前Profile与限制值
-- 3. 确认变更不影响关键业务会话
-- 4. 准备回滚语句

-- 回滚模板:
-- ALTER PROFILE &profile_name LIMIT &resource_name &original_value;
```

## 变更安全控制

- **变更前**：记录当前Profile与资源限制值
- **变更中**：逐一执行ALTER语句，每次确认无异常
- **变更后**：验证资源限制生效，监控连接数变化
- **回滚**：使用记录的原值执行回滚语句
