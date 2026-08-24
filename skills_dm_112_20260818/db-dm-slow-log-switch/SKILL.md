---


name: "db-dm-slow-log-switch"
description: "达梦慢查询日志开关控制技能。核心能力：开启/关闭慢查询日志采集、调整慢查询阈值、设置SQL监控开关、查看当前慢查询配置状态。适用场景：临时开启慢查询采集排查问题、排查后关闭、慢查询阈值调整。禁用场景：不修改日志文件路径、不清理日志文件、不修改非日志类参数。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦数据库实例地址（host:port）"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦 慢查询日志开关控制

控制达梦数据库的慢查询日志采集开关，调整慢查询阈值和SQL监控配置，自动记录原值并生成回滚语句。

## 核心能力
- 开启/关闭SQL监控日志采集
- 调整慢查询阈值（MONITOR_SQL_TIME）
- 设置SQL日志掩码（SQL_LOG_MASK）
- 自动记录原值并生成回滚语句

## 适用场景
- 性能问题排查时临时开启慢查询采集
- 调整慢查询时间阈值
- 排查后关闭慢查询采集降低开销
- SQL追踪级别调整

## 禁用场景
- 不修改日志文件路径
- 不清理已有日志文件
- 不修改非日志类参数
- 变更前必须记录原值
- 排查后建议恢复原配置

## 查询当前慢查询配置

```sql
-- 查询慢查询与SQL监控相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DEFAULT_VALUE,
       IS_DYNAMIC,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ENABLE_MONITOR',
                     'MONITOR_SQL_TIME',
                     'MONITOR_INTERVAL',
                     'ENABLE_MONITOR_DMSQL',
                     'SVR_LOG',
                     'SQL_LOG_MASK',
                     'SQL_TRACE_MASK',
                     'TRACE_EXPRESS')
 ORDER BY PARA_NAME;

-- 查询慢SQL统计
SELECT COUNT(*) AS SLOW_SQL_COUNT,
       ROUND(AVG(EXEC_TIME / NULLIF(EXEC_NUM, 0)), 2) AS AVG_MS,
       ROUND(MAX(EXEC_TIME / NULLIF(EXEC_NUM, 0)), 2) AS MAX_MS
  FROM V$SQLSTAT
 WHERE EXEC_TIME / NULLIF(EXEC_NUM, 0) > 1000;
```

## 开启慢查询监控

```sql
-- 步骤1: 记录原值
SELECT PARA_NAME,
       PARA_VALUE AS OLD_VALUE,
       SYSDATE AS CHANGE_TIME
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ENABLE_MONITOR',
                     'MONITOR_SQL_TIME',
                     'ENABLE_MONITOR_DMSQL');

-- 原值记录：
-- ENABLE_MONITOR: <OLD_VALUE>
-- MONITOR_SQL_TIME: <OLD_VALUE>
-- ENABLE_MONITOR_DMSQL: <OLD_VALUE>

-- 步骤2: 开启SQL监控
CALL SP_SET_PARA_VALUE(1, 'ENABLE_MONITOR', 1);

-- 步骤3: 设置慢查询阈值（单位毫秒，默认1000）
-- 例如设置阈值为500毫秒
CALL SP_SET_PARA_VALUE(1, 'MONITOR_SQL_TIME', 500);

-- 步骤4: 开启DMSQL监控
CALL SP_SET_PARA_VALUE(1, 'ENABLE_MONITOR_DMSQL', 1);

-- 步骤5: 验证配置
SELECT PARA_NAME,
       PARA_VALUE AS NEW_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ENABLE_MONITOR',
                     'MONITOR_SQL_TIME',
                     'ENABLE_MONITOR_DMSQL');

-- 步骤6: 生成回滚语句
-- 回滚SQL:
-- CALL SP_SET_PARA_VALUE(1, 'ENABLE_MONITOR', <OLD_VALUE>);
-- CALL SP_SET_PARA_VALUE(1, 'MONITOR_SQL_TIME', <OLD_VALUE>);
-- CALL SP_SET_PARA_VALUE(1, 'ENABLE_MONITOR_DMSQL', <OLD_VALUE>);
```

## 关闭慢查询监控

```sql
-- 记录原值
SELECT PARA_NAME, PARA_VALUE AS OLD_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ENABLE_MONITOR',
                     'MONITOR_SQL_TIME',
                     'ENABLE_MONITOR_DMSQL');

-- 关闭SQL监控
CALL SP_SET_PARA_VALUE(1, 'ENABLE_MONITOR', 0);

-- 关闭DMSQL监控
CALL SP_SET_PARA_VALUE(1, 'ENABLE_MONITOR_DMSQL', 0);

-- 验证
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ENABLE_MONITOR', 'ENABLE_MONITOR_DMSQL');

-- 回滚: CALL SP_SET_PARA_VALUE(1, 'ENABLE_MONITOR', <OLD_VALUE>);
--       CALL SP_SET_PARA_VALUE(1, 'ENABLE_MONITOR_DMSQL', <OLD_VALUE>);
```

## 调整慢查询阈值

```sql
-- 记录原值
SELECT PARA_VALUE AS OLD_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'MONITOR_SQL_TIME';

-- 设置慢查询阈值为200毫秒
CALL SP_SET_PARA_VALUE(1, 'MONITOR_SQL_TIME', 200);

-- 验证
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'MONITOR_SQL_TIME';

-- 回滚: CALL SP_SET_PARA_VALUE(1, 'MONITOR_SQL_TIME', <OLD_VALUE>);
```

## 调整SQL日志掩码

```sql
-- 查询当前SQL日志掩码
SELECT PARA_NAME,
       PARA_VALUE AS OLD_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('SQL_LOG_MASK', 'SQL_TRACE_MASK');

-- SQL_LOG_MASK掩码说明：
-- 1: 记录所有SQL
-- 2: 记录DML
-- 3: 记录DDL
-- 4: 记录存储过程
-- 可用位运算组合

-- 开启全部SQL日志
CALL SP_SET_PARA_VALUE(1, 'SQL_LOG_MASK', 7);

-- 仅记录DML和DDL
-- CALL SP_SET_PARA_VALUE(1, 'SQL_LOG_MASK', 6);

-- 验证
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'SQL_LOG_MASK';

-- 回滚: CALL SP_SET_PARA_VALUE(1, 'SQL_LOG_MASK', <OLD_VALUE>);
```

## 开启/关闭SVR_LOG

```sql
-- 查询当前SVR_LOG状态
SELECT PARA_VALUE AS OLD_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'SVR_LOG';

-- 开启服务器日志
CALL SP_SET_PARA_VALUE(1, 'SVR_LOG', 1);

-- 关闭服务器日志
-- CALL SP_SET_PARA_VALUE(1, 'SVR_LOG', 0);

-- 验证
SELECT PARA_NAME, PARA_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'SVR_LOG';

-- 回滚: CALL SP_SET_PARA_VALUE(1, 'SVR_LOG', <OLD_VALUE>);
```

## 变更检查清单

1. 变更前记录所有相关参数原值
2. 确认参数为动态可修改
3. 变更后验证新值已生效
4. 保留回滚SQL语句
5. 排查结束后恢复原配置
6. 确认开启慢查询监控后性能影响在可接受范围
