---


name: "db-dm-config-simple-modify"
description: "达梦常规非核心配置轻量修改技能。核心能力：对运行时可改的非核心参数执行SP_SET_PARA_VALUE轻量修改，自动记录原值与回滚语句。适用场景：会话级/系统级轻量参数调整、日志阈值微调、临时性能参数变更。禁用场景：不修改需重启生效的核心参数（MEMORY_POOL/MAX_SESSIONS等）、不修改安全配置。"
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
# 达梦 常规非核心配置轻量修改

对达梦数据库运行时可修改的非核心参数执行轻量修改，自动记录原值并生成回滚语句，确保变更安全可逆。

## 核心能力
- 对运行时可改参数执行SP_SET_PARA_VALUE修改
- 自动记录参数原值与变更时间
- 生成回滚SQL语句
- 参数安全校验（禁止修改核心破坏性参数）

## 适用场景
- 会话级/系统级轻量参数调整
- 日志阈值临时微调
- 临时性能参数变更
- SQL监控开关调整

## 禁用场景
- 不修改需重启生效的核心参数（MEMORY_POOL、MAX_SESSIONS、BUFFER等）
- 不修改认证与安全配置
- 不修改字符集与兼容模式
- 不直接编辑dm.ini配置文件
- 变更前必须记录原值

## 查询可修改参数

```sql
-- 查询当前参数值与是否可在线修改
SELECT PARA_NAME,
       PARA_VALUE,
       DEFAULT_VALUE,
       IS_DYNAMIC,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('SORT_BUF_SIZE',
                     'HJ_BUF_SIZE',
                     'HAGR_HASH_SIZE',
                     'TRX_TIMEOUT',
                     'ENABLE_MONITOR',
                     'MONITOR_SQL_TIME',
                     'MONITOR_INTERVAL',
                     'ENABLE_MONITOR_DMSQL',
                     'SVR_LOG',
                     'SQL_LOG_MASK',
                     'SQL_TRACE_MASK',
                     'UNDO_RETENTION',
                     'OPTIMIZER_MODE',
                     'MAX_EP_STMT_NUM',
                     'BTR_SPLIT_NUM',
                     'BNGBVL_FLAG')
 ORDER BY PARA_NAME;

-- 查询参数修改历史
SELECT PARA_NAME,
       PARA_VALUE AS CURRENT_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE IS_DYNAMIC = 1
 ORDER BY PARA_NAME;
```

## 参数修改流程

```sql
-- 步骤1: 记录参数原值（变更前执行）
-- 示例：修改 SORT_BUF_SIZE
SELECT PARA_NAME,
       PARA_VALUE AS OLD_VALUE,
       SYSDATE AS CHANGE_TIME
  FROM V$PARAMETER
 WHERE PARA_NAME = 'SORT_BUF_SIZE';

-- 原值记录格式（请手动保存到变更记录表或文档）：
-- PARAMETER: SORT_BUF_SIZE
-- OLD_VALUE: <查询到的原值>
-- CHANGE_TIME: <当前时间>

-- 步骤2: 执行参数修改
-- SP_SET_PARA_VALUE(scope, para_name, value)
-- scope: 1=系统级(读写dm.ini), 2=会话级, 0=仅内存
CALL SP_SET_PARA_VALUE(1, 'SORT_BUF_SIZE', 50);

-- 步骤3: 验证修改结果
SELECT PARA_NAME,
       PARA_VALUE AS NEW_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME = 'SORT_BUF_SIZE';

-- 步骤4: 生成回滚语句
-- 回滚SQL（将原值填回）：
-- CALL SP_SET_PARA_VALUE(1, 'SORT_BUF_SIZE', <OLD_VALUE>);
```

## 常见轻量参数修改示例

```sql
-- 修改UNDO_RETENTION（回滚段保留时间）
-- 记录原值
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'UNDO_RETENTION';
-- 修改为900秒
CALL SP_SET_PARA_VALUE(1, 'UNDO_RETENTION', 900);
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'UNDO_RETENTION', <OLD_VALUE>);

-- 修改TRX_TIMEOUT（事务超时时间，单位秒）
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'TRX_TIMEOUT';
-- 修改为300秒
CALL SP_SET_PARA_VALUE(1, 'TRX_TIMEOUT', 300);
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'TRX_TIMEOUT', <OLD_VALUE>);

-- 修改OPTIMIZER_MODE（优化器模式）
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'OPTIMIZER_MODE';
-- 修改为1（FIRST_ROWS优化）
CALL SP_SET_PARA_VALUE(1, 'OPTIMIZER_MODE', 1);
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'OPTIMIZER_MODE', <OLD_VALUE>);

-- 修改ENABLE_MONITOR（监控开关）
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'ENABLE_MONITOR';
-- 开启监控
CALL SP_SET_PARA_VALUE(1, 'ENABLE_MONITOR', 1);
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'ENABLE_MONITOR', <OLD_VALUE>);

-- 修改MONITOR_SQL_TIME（SQL监控阈值，单位毫秒）
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MONITOR_SQL_TIME';
-- 设置阈值为1000毫秒
CALL SP_SET_PARA_VALUE(1, 'MONITOR_SQL_TIME', 1000);
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'MONITOR_SQL_TIME', <OLD_VALUE>);
```

## 使用SP_SET_PARA_DOUBLE_VALUE修改浮点参数

```sql
-- 查询浮点类型参数
SELECT PARA_NAME,
       PARA_VALUE,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MAX_OS_MEMORY',
                     'CACHE_POOL_SIZE_RATIO')
 ORDER BY PARA_NAME;

-- 修改MAX_OS_MEMORY（操作系统内存使用比例）
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'MAX_OS_MEMORY';
-- 修改为80.0
CALL SP_SET_PARA_DOUBLE_VALUE(1, 'MAX_OS_MEMORY', 80.0);
-- 回滚: CALL SP_SET_PARA_DOUBLE_VALUE(1, 'MAX_OS_MEMORY', <OLD_VALUE>);
```

## 禁止修改的核心参数清单

```sql
-- 以下参数不通过本技能修改，需走变更工单并重启实例：
-- MEMORY_POOL          -- 内存池大小
-- MEMORY_TARGET        -- 内存目标
-- MAX_SESSIONS         -- 最大会话数
-- MAX_SESSION_STATEMENT -- 最大语句数
-- BUFFER               -- 缓冲区大小
-- MAX_BUFFER           -- 最大缓冲区
-- WORK_THREAD_THREADS  -- 工作线程数
-- IO_THR_GROUPS        -- IO线程组数
-- CHARSET              -- 字符集
-- COMPATIBLE_MODE      -- 兼容模式
-- UNDO_EXTENTS         -- 回滚段扩展数
-- REDO_BUF_SIZE        -- Redo缓冲区大小

-- 查询核心参数当前值（仅供参考，不可通过本技能修改）
SELECT PARA_NAME,
       PARA_VALUE,
       IS_DYNAMIC,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MEMORY_POOL',
                     'MAX_SESSIONS',
                     'BUFFER',
                     'MAX_BUFFER',
                     'WORK_THREAD_THREADS',
                     'CHARSET',
                     'COMPATIBLE_MODE')
 ORDER BY PARA_NAME;
```

## 变更检查清单

1. 变更前记录参数原值
2. 确认参数为动态可修改（IS_DYNAMIC = 1）
3. 确认参数不在禁止修改清单中
4. 变更后验证新值已生效
5. 保留回滚SQL语句
6. 在低峰期执行变更
