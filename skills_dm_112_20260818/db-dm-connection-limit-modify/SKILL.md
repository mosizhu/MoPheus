---


name: "db-dm-connection-limit-modify"
description: "达梦连接数限制微调技能。核心能力：调整系统级最大连接数参数（MAX_SESSIONS等），自动记录原值并生成回滚语句。适用场景：单实例连接数限制、防止连接风暴、容量扩容后连接数调整。禁用场景：不修改全局核心内存参数、不修改认证配置、不终止已有连接。"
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
# 达梦 连接数限制微调

调整达梦数据库的系统级最大连接数相关参数，自动记录原值并生成回滚语句，确保连接数变更安全可控。

## 核心能力
- 查询当前连接数限制与实际使用情况
- 调整MAX_SESSIONS等连接数参数
- 自动记录原值并生成回滚SQL
- 连接数变更安全校验

## 适用场景
- 单实例连接数限制调整
- 防止应用连接风暴
- 容量扩容后连接数调整
- 多租户连接配额管理

## 禁用场景
- 不修改全局核心内存参数（MEMORY_POOL等）
- 不修改认证配置（dm.ini安全相关参数）
- 不终止已有连接（KILL归运维操作）
- 仅限连接数限制微调
- MAX_SESSIONS修改需确认内存是否充足

## 查询当前连接数配置

```sql
-- 查询连接数相关参数
SELECT PARA_NAME,
       PARA_VALUE,
       DEFAULT_VALUE,
       IS_DYNAMIC,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MAX_SESSIONS',
                     'MAX_SESSION_STATEMENT',
                     'MAX_EP_STMT_NUM',
                     'SESSION_TIMEOUT',
                     'CONNECT_IDLE_TIME',
                     'MAX_EXPR_DEPTH',
                     'BAK_THR_GROUPS')
 ORDER BY PARA_NAME;

-- 查询当前连接数使用率
SELECT COUNT(*) AS CURRENT_SESSIONS,
       (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MAX_SESSIONS') AS MAX_SESSIONS,
       ROUND(COUNT(*) * 100.0 /
         (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MAX_SESSIONS'), 2) AS USAGE_PCT,
       SUM(CASE WHEN STATE = 'ACTIVE' THEN 1 ELSE 0 END) AS ACTIVE_SESSIONS,
       SUM(CASE WHEN STATE = 'IDLE' THEN 1 ELSE 0 END) AS IDLE_SESSIONS
  FROM V$SESSIONS;

-- 查询连接来源分布
SELECT CLNT_IP,
       COUNT(*) AS SESSION_COUNT,
       MAX(CREATE_TIME) AS LAST_CONNECT
  FROM V$SESSIONS
 WHERE CLNT_IP IS NOT NULL
 GROUP BY CLNT_IP
 ORDER BY SESSION_COUNT DESC;
```

## 连接数修改流程

```sql
-- 步骤1: 记录原值（变更前执行）
SELECT PARA_NAME,
       PARA_VALUE AS OLD_VALUE,
       SYSDATE AS CHANGE_TIME
  FROM V$PARAMETER
 WHERE PARA_NAME = 'MAX_SESSIONS';

-- 原值记录：
-- PARAMETER: MAX_SESSIONS
-- OLD_VALUE: <查询到的原值>

-- 步骤2: 评估内存是否充足
-- MAX_SESSIONS增大需要额外的内存开销（每连接约2-4MB）
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MEMORY_POOL',
                     'MEMORY_TARGET',
                     'MAX_OS_MEMORY');

-- 步骤3: 执行修改
-- 注意：MAX_SESSIONS修改可能需要重启实例
-- 部分达梦版本支持在线修改，请先确认IS_DYNAMIC
CALL SP_SET_PARA_VALUE(1, 'MAX_SESSIONS', 500);

-- 步骤4: 验证修改结果
SELECT PARA_NAME,
       PARA_VALUE AS NEW_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'MAX_SESSIONS';

-- 步骤5: 生成回滚语句
-- 回滚SQL:
-- CALL SP_SET_PARA_VALUE(1, 'MAX_SESSIONS', <OLD_VALUE>);
```

## 修改MAX_SESSION_STATEMENT

```sql
-- 记录原值
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MAX_SESSION_STATEMENT';

-- 修改最大语句数（每个会话的最大语句句柄数）
CALL SP_SET_PARA_VALUE(1, 'MAX_SESSION_STATEMENT', 1000);

-- 验证
SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MAX_SESSION_STATEMENT';
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'MAX_SESSION_STATEMENT', <OLD_VALUE>);
```

## 修改CONNECT_IDLE_TIME

```sql
-- 查询当前空闲超时配置
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'CONNECT_IDLE_TIME';

-- 设置空闲超时为10分钟（单位：分钟）
CALL SP_SET_PARA_VALUE(1, 'CONNECT_IDLE_TIME', 10);

-- 验证
SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'CONNECT_IDLE_TIME';
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'CONNECT_IDLE_TIME', <OLD_VALUE>);
```

## 修改SESSION_TIMEOUT

```sql
-- 查询当前会话超时
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'SESSION_TIMEOUT';

-- 设置会话超时为600秒
CALL SP_SET_PARA_VALUE(1, 'SESSION_TIMEOUT', 600);

-- 验证
SELECT PARA_NAME, PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'SESSION_TIMEOUT';
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'SESSION_TIMEOUT', <OLD_VALUE>);
```

## 变更安全校验

```sql
-- 变更后连接数监控查询
SELECT COUNT(*) AS CURRENT_SESSIONS,
       (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MAX_SESSIONS') AS MAX_SESSIONS,
       ROUND(COUNT(*) * 100.0 /
         (SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MAX_SESSIONS'), 2) AS USAGE_PCT
  FROM V$SESSIONS;

-- 查询内存使用确认无异常
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MEMORY_POOL', 'MEMORY_TARGET');
```

## 变更检查清单

1. 变更前记录MAX_SESSIONS原值
2. 评估内存是否支持更大的连接数
3. 确认参数是否支持在线修改（IS_DYNAMIC）
4. 变更后验证连接数上限已调整
5. 保留回滚SQL语句
6. 变更后持续监控连接数与内存使用
