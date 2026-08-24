---


name: "db-dm-timezone-adjust"
description: "达梦时区标准化调整技能（可控轻量变更）。核心能力：查看当前时区配置、调整全局时区参数（ALTER SYSTEM SET TIME_ZONE），自动记录原值并生成回滚语句。适用场景：业务跨时区部署时统一时区、数据库迁移后时区对齐。禁用场景：不修改操作系统时区、不修改需重启的核心参数。"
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
# 达梦 时区标准化调整

查看并调整达梦数据库时区配置，支持全局时区参数修改，自动记录原值并生成回滚语句。

## 核心能力
- 查看当前全局/会话时区配置
- 调整全局时区参数（ALTER SYSTEM SET TIME_ZONE）
- 调整会话时区（SET TIME_ZONE）
- 自动记录原值并生成回滚SQL

## 适用场景
- 业务跨时区部署时统一时区
- 数据库迁移后时区对齐
- 修复时区不一致导致的时间查询偏差
- 应用系统时区标准化

## 禁用场景
- 不修改操作系统时区（OS timezone）
- 不修改需重启的核心参数
- 不批量改写历史数据时间戳
- 变更前必须记录原值

## 变更前安全检查清单
1. 记录当前时区原值
2. 确认业务当前无活跃时间敏感事务
3. 确认目标时区为合法IANA时区标识
4. 通知应用层确认时区兼容性
5. 准备回滚SQL语句

## 操作模板

```sql
-- ========== 1. 查看当前时区 ==========
-- 查询全局时区参数
SELECT PARA_NAME, PARA_VALUE, DESCRIPTION
  FROM V$PARAMETER
 WHERE UPPER(PARA_NAME) LIKE '%TIME_ZONE%';

-- 查询会话时区
SELECT SESSIONTIMEZONE AS SESSION_TZ,
       DBTIMEZONE AS DB_TZ,
       SYSDATE,
       CURRENT_TIMESTAMP
  FROM DUAL;

-- 查询时区相关函数
SELECT TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI:SS') AS DB_TIME,
       TZ_OFFSET(SESSIONTIMEZONE) AS OFFSET
  FROM DUAL;

-- ========== 2. 调整全局时区 ==========
-- 记录原值
SELECT PARA_VALUE AS OLD_TIME_ZONE
  FROM V$PARAMETER WHERE PARA_NAME = 'TIME_ZONE';

-- 修改全局时区为东八区
ALTER SYSTEM SET TIME_ZONE = '+08:00' DEFERRED;
-- 或使用IANA时区名
-- ALTER SYSTEM SET TIME_ZONE = 'Asia/Shanghai' DEFERRED;

-- ========== 3. 调整会话时区 ==========
-- 记录原值
SELECT SESSIONTIMEZONE AS OLD_SESSION_TZ FROM DUAL;

-- 设置会话时区
SET TIME_ZONE = '+08:00';

-- ========== 4. 验证修改 ==========
SELECT DBTIMEZONE AS NEW_DB_TZ,
       SESSIONTIMEZONE AS NEW_SESSION_TZ,
       SYSDATE,
       CURRENT_TIMESTAMP
  FROM DUAL;
```

## 回滚方案
```sql
-- 全局时区回滚:
-- ALTER SYSTEM SET TIME_ZONE = '<OLD_VALUE>' DEFERRED;
-- 示例: ALTER SYSTEM SET TIME_ZONE = '+00:00' DEFERRED;

-- 会话时区回滚:
-- SET TIME_ZONE = '<OLD_VALUE>';
```

## 输出格式
- 变更前状态：DBTIMEZONE、SESSIONTIMEZONE原值
- 变更后状态：DBTIMEZONE、SESSIONTIMEZONE新值
- 验证结果：SYSDATE、CURRENT_TIMESTAMP确认
- 回滚语句：ALTER SYSTEM SET TIME_ZONE回滚SQL

## 异常处理
- 无效时区标识 -> 使用IANA标准时区名或UTC偏移格式(+08:00)
- DEFERRED不生效 -> 检查参数是否支持动态修改，可能需要新会话生效
- 应用层时间异常 -> 确认应用连接字符串是否设置了时区参数
