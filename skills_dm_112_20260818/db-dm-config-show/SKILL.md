---
name: "db-dm-config-show"
description: "达梦关键参数当前值对照默认值/基线值的只读查询技能。核心能力：通过 SF_GET_PARA_VALUE(1/2,'PARAM') 与 V$PARAMETER 列出 BUFFER、MAX_BUFFER、MAX_SESSIONS、MAX_OS_MEMORY、ARCH_INI、MAL_INI、UNDO_RETENTION、ENABLE_MONITOR 等关键参数当前值，并与默认值/建议基线对照展示。适用场景：实例配置巡检、参数基线核对、变更前配置快照、故障排查前的配置采集。禁用场景：不修改任何配置参数、不执行实例启停、不编辑 dm.ini 配置文件、不采集业务数据。"
version: "v1.0.0"
tags: db-query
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
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 关键配置参数只读查看

只读采集达梦实例关键运行参数当前值，并与默认值/建议基线对照，为运维巡检、参数核对与变更前快照提供统一视图。本技能为只读（query），不修改任何配置。

## 核心能力
- 列出内存/会话/缓存/日志/高可用等关键参数当前值
- 通过 SF_GET_PARA_VALUE 读取系统级/会话级生效值
- 与 V$PARAMETER 的 DEFAULT_VALUE 及建议基线对照
- 输出结构化参数清单与偏差提示

## 适用场景
- 日常运维配置巡检与基线核对
- 变更前配置快照采集
- 故障排查前快速收集关键参数
- 容量/高可用评估前的配置确认

## 禁用场景
- 仅执行只读查询，不修改任何配置参数
- 不执行实例启停
- 不编辑 dm.ini 配置文件
- 不采集业务表数据

## 查询关键参数（系统级生效值）

注意：SF_GET_PARA_VALUE 第一参数为作用域，1=系统级（dm.ini 生效值），2=会话级。

```sql
-- 通过 SF_GET_PARA_VALUE 逐个读取关键参数当前生效值
SELECT 'BUFFER'         AS PARA, SF_GET_PARA_VALUE(1,'BUFFER')           AS CUR_VALUE FROM DUAL
UNION ALL SELECT 'MAX_BUFFER',       SF_GET_PARA_VALUE(1,'MAX_BUFFER')       FROM DUAL
UNION ALL SELECT 'MAX_SESSIONS',     SF_GET_PARA_VALUE(1,'MAX_SESSIONS')     FROM DUAL
UNION ALL SELECT 'MAX_OS_MEMORY',    SF_GET_PARA_VALUE(1,'MAX_OS_MEMORY')    FROM DUAL
UNION ALL SELECT 'ARCH_INI',         SF_GET_PARA_VALUE(1,'ARCH_INI')         FROM DUAL
UNION ALL SELECT 'MAL_INI',          SF_GET_PARA_VALUE(1,'MAL_INI')          FROM DUAL
UNION ALL SELECT 'UNDO_RETENTION',   SF_GET_PARA_VALUE(1,'UNDO_RETENTION')   FROM DUAL
UNION ALL SELECT 'ENABLE_MONITOR',   SF_GET_PARA_VALUE(1,'ENABLE_MONITOR')   FROM DUAL
UNION ALL SELECT 'SORT_BUF_SIZE',    SF_GET_PARA_VALUE(1,'SORT_BUF_SIZE')    FROM DUAL
UNION ALL SELECT 'HJ_BUF_SIZE',      SF_GET_PARA_VALUE(1,'HJ_BUF_SIZE')      FROM DUAL
UNION ALL SELECT 'CACHE_POOL_SIZE',  SF_GET_PARA_VALUE(1,'CACHE_POOL_SIZE')  FROM DUAL
UNION ALL SELECT 'DICT_BUF_SIZE',    SF_GET_PARA_VALUE(1,'DICT_BUF_SIZE')    FROM DUAL
UNION ALL SELECT 'WORKER_THREADS',   SF_GET_PARA_VALUE(1,'WORKER_THREADS')   FROM DUAL
UNION ALL SELECT 'TASK_THREADS',     SF_GET_PARA_VALUE(1,'TASK_THREADS')     FROM DUAL
UNION ALL SELECT 'LOG_BUF_SIZE',     SF_GET_PARA_VALUE(1,'LOG_BUF_SIZE')     FROM DUAL
UNION ALL SELECT 'CKPT_INTERVAL',    SF_GET_PARA_VALUE(1,'CKPT_INTERVAL')    FROM DUAL;
```

## 对照默认值与基线（V$PARAMETER）

```sql
-- 当前值 vs 默认值 vs 是否动态可改
SELECT PARA_NAME,
       PARA_VALUE      AS CUR_VALUE,
       DEFAULT_VALUE,
       CASE WHEN PARA_VALUE = DEFAULT_VALUE THEN '基线一致' ELSE '偏离默认' END AS DIFF_FLAG,
       IS_DYNAMIC,
       DESCRIPTION
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('BUFFER','MAX_BUFFER','MAX_SESSIONS','MAX_OS_MEMORY',
                     'ARCH_INI','MAL_INI','UNDO_RETENTION','ENABLE_MONITOR',
                     'SORT_BUF_SIZE','HJ_BUF_SIZE','CACHE_POOL_SIZE','DICT_BUF_SIZE',
                     'WORKER_THREADS','TASK_THREADS','LOG_BUF_SIZE','CKPT_INTERVAL')
 ORDER BY PARA_NAME;
```

## 分组查看（内存 / 会话 / 日志 / 高可用）

```sql
-- 内存相关
SELECT PARA_NAME, PARA_VALUE, DEFAULT_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('BUFFER','MAX_BUFFER','MEMORY_POOL','MAX_OS_MEMORY',
                     'CACHE_POOL_SIZE','DICT_BUF_SIZE','SORT_BUF_SIZE','HJ_BUF_SIZE')
 ORDER BY PARA_NAME;

-- 会话与并发
SELECT PARA_NAME, PARA_VALUE, DEFAULT_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MAX_SESSIONS','MAX_CONCURRENT_TRX','WORKER_THREADS','TASK_THREADS')
 ORDER BY PARA_NAME;

-- 日志与 redo
SELECT PARA_NAME, PARA_VALUE, DEFAULT_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('ARCH_INI','LOG_BUF_SIZE','CKPT_INTERVAL','RLOG_BUF_SIZE')
 ORDER BY PARA_NAME;

-- 高可用与归档
SELECT PARA_NAME, PARA_VALUE, DEFAULT_VALUE
  FROM V$PARAMETER
 WHERE PARA_NAME IN ('MAL_INI','ARCH_INI','TIMER_INI','RECOVERY_INI')
 ORDER BY PARA_NAME;
```

## 只读声明
本技能所有语句均为 SELECT / SF_GET_PARA_VALUE 只读查询，不产生任何数据或配置写操作，对实例无副作用。

## 异常处理
- 若连接失败（网络/鉴权）：提示检查 instance_host:instance_port 连通性与 SYSDBA 凭据，不输出数据库内部错误信息。
- 若参数返回空值：提示该参数当前版本未启用或拼写有误，不抛出原始堆栈。
- 若实例处于 MOUNT/RESTRICT 状态：仅可读取部分参数，提示状态受限。

## 输出模板
```json
{
  "skill": "db-dm-config-show",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "read_only": true,
  "params": [
    {"para": "BUFFER", "cur_value": "1000", "default_value": "1000", "diff": "基线一致", "is_dynamic": 0, "note": "需重启生效"},
    {"para": "MAX_SESSIONS", "cur_value": "100", "default_value": "100", "diff": "基线一致", "is_dynamic": 1, "note": ""}
  ],
  "summary": "关键参数与基线一致性：16/16 一致"
}
```
