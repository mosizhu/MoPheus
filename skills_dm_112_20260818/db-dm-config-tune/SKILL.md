---


name: "db-dm-config-tune"
description: "达梦数据库参数调优方案生成与落地技能（可控轻量变更）。核心能力：根据负载画像生成调优方案（MEMORY_POOL/MAX_SESSIONS/BUFFER_POOL/HJ_BUF_SIZE等），使用ALTER SYSTEM SET或修改dm.ini，内置变更前检查清单与回滚方案。适用场景：实例参数调优、容量扩容后参数调整。禁用场景：不修改核心破坏性参数、不执行DROP/TRUNCATE；仅限低风险参数。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标达梦实例地址"
  - name: "workload_profile"
    type: "string"
    required: true
    default: ""
    desc: "负载画像：oltp_high_concurrency / olap_analytics / mixed / default"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-14"
---
# 达梦数据库参数调优方案生成与落地

> 根据负载画像生成调优方案，使用 ALTER SYSTEM SET 或修改 dm.ini，内置变更前检查清单与回滚方案。

## 核心能力
- 单一职责：低风险参数调优方案生成与落地（可控轻量变更）。

## 禁用场景
- 不修改核心破坏性参数（PAGE_SIZE/字符集/COMPATIBLE_MODE）、不执行DROP/TRUNCATE。
- 仅限低风险参数；变更前必须备份原dm.ini与记录原值。

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SELECT STATUS$ FROM v$instance;` | OPEN |
| 当前配置备份 | `cp dm.ini dm.ini.bak` | 备份成功 |
| 原值记录 | `SELECT PARA_NAME, PARA_VALUE FROM v$dm_ini;` | 记录原值 |
| 内存余量 | OS检查 | MEMORY_POOL不超物理内存60% |
| 低峰期 | 业务确认 | 建议在低峰执行 |

## 负载画像 → 调优方向

| workload_profile | 重点参数 | 方向 |
|------------------|---------|------|
| oltp_high_concurrency | MAX_SESSIONS, BUFFER_POOL, POOL_SIZE, WORKER_THREADS | 提会话与缓存 |
| olap_analytics | HJ_BUF_SIZE, HAGR_BUF_SIZE, SORT_BUF_SIZE, PARALLEL_THRD_NUM | 提排序/哈希内存与并行 |
| mixed | 上述综合 | 均衡 |
| default | 仅输出基线建议 | 保守 |

## 调优方案与落地

### 动态参数（ALTER SYSTEM SET 即时生效）
```sql
-- 会话数
ALTER SYSTEM SET 'MAX_SESSIONS' = 1000 DEFERRED;

-- 内存池
ALTER SYSTEM SET 'MEMORY_POOL' = 2000 DEFERRED;
ALTER SYSTEM SET 'MEMORY_TARGET' = 4000 DEFERRED;

-- 排序/哈希缓冲
ALTER SYSTEM SET 'SORT_BUF_SIZE' = 50 DEFERRED;
ALTER SYSTEM SET 'HJ_BUF_SIZE' = 50 DEFERRED;
ALTER SYSTEM SET 'HAGR_BUF_SIZE' = 50 DEFERRED;

-- 并行线程
ALTER SYSTEM SET 'PARALLEL_THRD_NUM' = 16 DEFERRED;

-- 验证
SELECT PARA_NAME, PARA_VALUE FROM v$dm_ini
WHERE PARA_NAME IN ('MAX_SESSIONS', 'MEMORY_POOL', 'SORT_BUF_SIZE');
```
**回滚**: `ALTER SYSTEM SET '<param>' = <原值> DEFERRED;`

### 静态参数（修改dm.ini，需重启生效）
```ini
# /opt/dmdbms/data/dm.ini
MEMORY_POOL = 2000
MEMORY_TARGET = 4000
BUFFER_POOL = 8000
MAX_SESSIONS = 1000
WORKER_THREADS = 16
HJ_BUF_SIZE = 50
SORT_BUF_SIZE = 50
PARALLEL_THRD_NUM = 16
```
> 修改dm.ini后需重启：`DmServiceDMSERVER restart`

## 变更后验证
```sql
SELECT PARA_NAME, PARA_VALUE FROM v$dm_ini
WHERE PARA_NAME IN ('MEMORY_POOL', 'BUFFER_POOL', 'MAX_SESSIONS');

-- 缓存命中率
SELECT ROUND((1 - PHY_READ_CNT / NULLIF(SES_READ_CNT, 0)) * 100, 2) AS hit_rate
FROM v$bufferpool;
```

## 异常处理
- 参数值非法时拒绝并提示。
- ALTER SYSTEM失败返回结构化错误；已生效参数按回滚方案恢复。
