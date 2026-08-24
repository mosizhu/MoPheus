---
name: "db-dm-log-level-adjust"
description: "达梦轻量日志参数微调技能。核心能力：对 SVR_LOG、SVR_LOG_FILE_NUM、SVR_LOG_FILE_SIZE、SVR_LOG_BUF_SIZE、LOG_BUF_SIZE 等日志与异步刷盘相关动态参数执行 SP_SET_PARA_VALUE / ALTER SYSTEM SET 轻量调整，自动记录原值并生成回滚语句。适用场景：系统诊断日志开关调整、SQL日志开关临时开启、日志滚动参数微调、日志写入缓冲临时调整。禁用场景：不修改影响业务的非日志参数（内存池/连接数/优化器/字符集等）、不修改安全与认证配置、不直接编辑 dm.ini、不修改需重启生效且未在变更窗口内的核心参数。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 5236
    desc: "达梦实例端口"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 轻量日志参数微调

对达梦运行时可调整的动态日志参数执行轻量修改，自动记录原值并生成回滚语句，确保变更安全可逆。仅限日志/异步刷盘相关参数，严禁触及业务核心参数。

## 核心能力
- 调整系统诊断日志开关 SVR_LOG
- 调整日志滚动参数 SVR_LOG_FILE_NUM / SVR_LOG_FILE_SIZE
- 调整系统日志缓冲 SVR_LOG_BUF_SIZE 与 redo 日志写入缓冲 LOG_BUF_SIZE（仅动态生效范围）
- 自动记录参数原值并生成回滚 SQL

## 适用场景
- 系统诊断日志开关临时开启
- SQL日志开关调整（SVR_LOG=1 后由 sqllog.ini 控制明细）
- 日志文件轮转数量/大小微调
- 日志写入缓冲临时调整

## 禁用场景
- 不修改影响业务的非日志参数（BUFFER/MAX_SESSIONS/OPTIMIZER_MODE/CHARSET 等）
- 不修改安全与认证配置（密码策略/审计/SSL 相关）
- 不直接编辑 dm.ini 配置文件
- 不修改需重启生效且未在变更窗口内的核心参数

## 变更前检查清单
1. 确认目标参数属于日志/异步刷盘类且 IS_DYNAMIC=1（可在线修改）。
2. 记录参数当前原值（见下「步骤1」）。
3. 确认变更在业务低峰期执行，并已通知相关运维人员。
4. 确认参数不在「禁止修改参数清单」中。
5. 预留回滚 SQL，并确认可立即执行。

## 查询当前日志参数

```sql
SELECT PARA_NAME,
       PARA_VALUE   AS CUR_VALUE,
       DEFAULT_VALUE,
       IS_DYNAMIC,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('SVR_LOG','SVR_LOG_FILE_NUM','SVR_LOG_FILE_SIZE',
                     'SVR_LOG_BUF_SIZE','LOG_BUF_SIZE')
 ORDER BY PARA_NAME;
```

> 说明：「日志级别」在达梦中由 SVR_LOG（系统诊断日志总开关）配合 sqllog.ini 的 SQL_LOG_MASK / MIN_EXEC_TIME 实现。本技能只调整总开关与滚动/缓冲参数；明细级别交由 sqllog.ini 管理，不在本技能直接编辑范围内。

## 修改流程（以 SVR_LOG 为例）

```sql
-- 步骤1: 记录原值（变更前必执行）
SELECT PARA_NAME, PARA_VALUE AS OLD_VALUE, SYSDATE AS CHANGE_TIME
  FROM V$PARAMETER
 WHERE PARA_NAME = 'SVR_LOG';
-- 记录：SVR_LOG 原值 = <OLD_VALUE>

-- 步骤2: 执行修改（系统级写 dm.ini）
CALL SP_SET_PARA_VALUE(1, 'SVR_LOG', 1);

-- 或使用 SQL 语法等效设置（BOTH=同时改内存与文件）
ALTER SYSTEM SET 'SVR_LOG' = 1 BOTH;

-- 步骤3: 验证生效
SELECT PARA_NAME, PARA_VALUE AS NEW_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME = 'SVR_LOG';

-- 步骤4: 回滚语句（保留备用）
-- CALL SP_SET_PARA_VALUE(1, 'SVR_LOG', <OLD_VALUE>);
```

## 其它日志参数修改示例

```sql
-- SVR_LOG_FILE_NUM（系统日志文件轮转数量）
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'SVR_LOG_FILE_NUM';
CALL SP_SET_PARA_VALUE(1, 'SVR_LOG_FILE_NUM', 30);
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'SVR_LOG_FILE_NUM', <OLD_VALUE>);

-- SVR_LOG_FILE_SIZE（单个系统日志文件大小，单位 MB）
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'SVR_LOG_FILE_SIZE';
CALL SP_SET_PARA_VALUE(1, 'SVR_LOG_FILE_SIZE', 512);
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'SVR_LOG_FILE_SIZE', <OLD_VALUE>);

-- SVR_LOG_BUF_SIZE（系统日志缓冲大小）
SELECT PARA_VALUE FROM V$PARAMETER WHERE PARA_NAME = 'SVR_LOG_BUF_SIZE';
CALL SP_SET_PARA_VALUE(1, 'SVR_LOG_BUF_SIZE', 1024);
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'SVR_LOG_BUF_SIZE', <OLD_VALUE>);

-- LOG_BUF_SIZE（redo 日志写入缓冲，单位 MB；先确认 IS_DYNAMIC）
SELECT PARA_NAME, PARA_VALUE, IS_DYNAMIC
  FROM V$PARAMETER WHERE PARA_NAME = 'LOG_BUF_SIZE';
-- 仅当 IS_DYNAMIC=1 时在线调整：
CALL SP_SET_PARA_VALUE(1, 'LOG_BUF_SIZE', 64);
-- 回滚: CALL SP_SET_PARA_VALUE(1, 'LOG_BUF_SIZE', <OLD_VALUE>);
```

## 禁止修改的参数清单
以下非日志/业务核心参数不通过本技能修改：
- 内存类：BUFFER、MAX_BUFFER、MEMORY_POOL、CACHE_POOL_SIZE、MAX_OS_MEMORY
- 会话类：MAX_SESSIONS、MAX_CONCURRENT_TRX、WORKER_THREADS、TASK_THREADS
- 优化器/兼容：OPTIMIZER_MODE、COMPATIBLE_MODE、CHARSET
- 安全类：PWD_POLICY、ENABLE_AUDIT、SSL_*

## 回滚方案
- 每次变更前必须记录 PARA_NAME + OLD_VALUE + 变更时间到变更记录。
- 回滚即调用对应 SP_SET_PARA_VALUE(1, para, OLD_VALUE) 或 ALTER SYSTEM SET para=OLD_VALUE BOTH。
- 若 SVR_LOG 开启后产生大量日志：优先调回原值（关闭或调小），并依靠日志轮转清理多余文件，不手动删除在线日志文件。
- 所有回滚语句需在变更记录中留存，确保可即时执行。

## 安全边界
- 仅限动态日志/异步刷盘参数（IS_DYNAMIC=1）的轻量调整。
- 每次变更原子、可回滚，禁止在同一次变更中批量修改多个非日志参数。
- 变更窗口为业务低峰，且必须记录原值与回滚语句。
- 不直接编辑 dm.ini，全部经 SP_SET_PARA_VALUE / ALTER SYSTEM SET 落盘。

## 异常处理
- 若参数 IS_DYNAMIC=0：提示需重启生效，不在本技能范围，建议走变更工单，不执行修改。
- 若 SP_SET_PARA_VALUE 执行报权限不足：提示使用具备系统参数修改权限账号，不暴露底层错误。
- 若修改后日志暴涨：提示立即按回滚方案恢复，并评估磁盘空间。
- 不返回数据库原始错误堆栈。

## 输出模板
```json
{
  "skill": "db-dm-log-level-adjust",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "changed": [
    {"para": "SVR_LOG", "old_value": "0", "new_value": "1", "rollback": "CALL SP_SET_PARA_VALUE(1,'SVR_LOG',0);"}
  ],
  "note": "日志参数已在线调整，原值与回滚语句已记录"
}
```
