---
name: "db-dm-os-monitor"
description: "达梦实例所在主机 OS 资源只读监控技能。核心能力：结合达梦视图（V$SYSTEMINFO、V$CPU、V$MEM_POOL、V$THREADS、V$FILESTAT）与可选 OS 命令（top/free/df/iostat）采集 CPU、内存、磁盘、IO 资源使用，并关联数据库线程与数据文件 IO，只读展示。适用场景：主机资源巡检、CPU/内存/磁盘瓶颈定位、数据库线程与 OS 资源关联分析、容量预警前的资源快照。禁用场景：不修改任何配置、不执行实例启停、不写入/清理文件、不对业务表做写操作。"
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
# 达梦 OS 资源监控

只读采集达梦实例所在主机的 CPU / 内存 / 磁盘 / IO 资源使用，并通过达梦内部视图关联到数据库线程与数据文件 IO，输出资源健康视图。本技能为只读（query），OS 侧命令仅在具备主机采集权限时执行。

## 核心能力
- 采集 CPU 使用（V$CPU / 系统视图）
- 采集内存使用与达梦内存池压力（V$MEM_POOL / OS free）
- 采集磁盘使用与数据文件 IO（V$FILESTAT / OS df）
- 关联数据库后台线程（V$THREADS）与 CPU/资源消耗
- 只读展示，输出资源健康度

## 适用场景
- 主机资源例行巡检
- CPU/内存/磁盘瓶颈定位
- 数据库线程与 OS 资源关联分析
- 容量预警前的资源快照采集

## 禁用场景
- 仅执行只读查询与采集，不修改任何配置
- 不执行实例启停
- 不写入或清理任何文件（日志/归档/数据文件）
- 不对业务表做写操作
- OS 命令仅在具备主机只读采集权限时执行

## CPU 监控（V$CPU）

```sql
-- 各核使用率
SELECT CPU_ID, RATE AS CPU_USE_PCT
  FROM V$CPU
 ORDER BY CPU_ID;

-- 系统概要（OS 视角）
SELECT * FROM V$SYSTEMINFO;
```

## 内存监控（V$MEM_POOL + OS）

```sql
-- 达梦内存池占用
SELECT POOL,
       SUM(TOTAL_SIZE)/1024/1024 AS TOTAL_MB,
       SUM(N_FREE)/1024/1024     AS FREE_MB,
       SUM(TOTAL_SIZE - N_FREE)/1024/1024 AS USED_MB
  FROM V$MEM_POOL
 GROUP BY POOL
 ORDER BY USED_MB DESC;

-- OS 内存（需主机权限，只读）
-- free -m
-- cat /proc/meminfo | head -5
```

## 磁盘与数据文件 IO（V$FILESTAT + OS）

```sql
-- 各数据文件物理读/写
SELECT TS.NAME       AS TABLESPACE,
       DF.PATH,
       FS.READ_CNT,
       FS.WRITE_CNT,
       FS.READ_TIME,
       FS.WRITE_TIME
  FROM V$FILESTAT FS
  JOIN V$DATAFILE DF ON FS.FILE_ID = DF.FILE_ID
  JOIN V$TABLESPACE TS ON DF.GROUP_ID = TS.ID
 ORDER BY (FS.READ_CNT + FS.WRITE_CNT) DESC;

-- OS 磁盘使用（需主机权限，只读）
-- df -h
-- iostat -x 1 3
```

## 数据库线程关联（V$THREADS）

```sql
-- 后台线程与调度情况
SELECT NAME,
       THREAD_ID,
       STATUS,
       CPU_USE,
       SCHED_CNT
  FROM V$THREADS
 ORDER BY CPU_USE DESC;
```

## 只读声明
本技能所有达梦语句均为 SELECT 只读查询；OS 命令仅使用 top/free/df/iostat 等只读监控命令，不产生写操作，对实例与主机无副作用。

## 异常处理
- 若 V$CPU/V$SYSTEMINFO 为空：提示实例状态受限或视图权限不足，不暴露底层错误。
- 若 OS 命令无权限：提示需在数据库主机以只读方式执行，或仅依赖达梦内部视图输出。
- 若磁盘使用率过高（如 >85%）：提示关注归档盘与数据盘空间，建议转 db-dm-archive-manage 处理，本技能不改配置。
- 不返回数据库或 OS 原始错误堆栈。

## 输出模板
```json
{
  "skill": "db-dm-os-monitor",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "read_only": true,
  "cpu": {"cores": 8, "avg_use_pct": 23.5},
  "mem": {"total_mb": 32768, "db_used_mb": 8192, "os_free_mb": 4096},
  "disk": {"data_pct": 61, "arch_pct": 44},
  "top_threads": [{"name": "IO", "cpu_use": 12.3}],
  "health": "正常"
}
```
