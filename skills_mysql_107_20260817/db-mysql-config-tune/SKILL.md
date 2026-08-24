---
name: "db-mysql-config-tune"
description: "MySQL my.cnf调优方案生成与落地技能（可控轻量变更）。核心能力：根据负载画像生成调优方案（innodb_buffer_pool_size/io_capacity/max_connections/thread_cache_size等），对动态参数用SET PERSIST即时生效、对静态参数落盘my.cnf（+重启说明），并内置变更前检查清单与回滚方案。适用场景：实例参数调优、容量扩容后参数调整、高并发/分析型负载适配。禁用场景：不修改核心破坏性参数（如sql_mode/字符集/数据目录）、不执行DROP/TRUNCATE、不调整复制拓扑；仅限低风险参数，变更前必须备份原配置。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "目标MySQL实例地址（host:port）"
  - name: "workload_profile"
    type: "string"
    required: true
    default: ""
    desc: "负载画像：oltp_high_concurrency / olap_analytics / mixed / default（决定调优方向）"
support_db: mysql
safe_level: "modify"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL my.cnf 调优方案生成与落地

> 根据负载画像生成调优方案，对动态参数用 SET PERSIST 即时生效、对静态参数落盘 my.cnf，内置变更前检查清单与回滚方案。本技能仅限低风险参数，自包含。

## 核心能力
- 单一职责：低风险参数调优方案生成与落地（可控轻量变更）。

## 适用场景
- 实例参数调优、容量扩容后参数调整、高并发/分析型负载适配。

## 禁用场景 / 安全边界
- 不修改核心破坏性参数（sql_mode / 字符集 / 数据目录）、不执行 DROP/TRUNCATE、不调整复制拓扑。
- 仅限低风险参数；变更前必须备份原 my.cnf 与记录原值；仅按需手动触发。

## 变更前安全检查清单

| 检查项 | 检查方式 | 通过标准 |
|--------|----------|----------|
| 实例状态 | `SHOW STATUS LIKE 'Uptime'` | Uptime > 0 |
| 当前配置备份 | `cp my.cnf my.cnf.bak.$(date +%F)` | 备份成功 |
| 原值记录 | `SHOW VARIABLES LIKE '<param>'` | 记录原值用于回滚 |
| 内存余量 | OS检查 | buffer pool 调整不超物理内存75% |
| 低峰期 | 业务确认 | 建议在低峰执行 |

## 负载画像 → 调优方向

| workload_profile | 重点参数 | 方向 |
|------------------|---------|------|
| oltp_high_concurrency | max_connections, thread_cache_size, innodb_io_capacity, innodb_buffer_pool_size | 提连接复用与IO吞吐 |
| olap_analytics | innodb_buffer_pool_size, innodb_io_capacity_max, sort/join buffer | 提缓存与批量IO |
| mixed | 上述综合，取均衡值 | 均衡 |
| default | 仅输出基线建议，不改变现状 | 保守 |

## 调优方案与落地

### 动态参数（SET PERSIST 即时生效）
```sql
-- 连接与线程缓存
SET PERSIST max_connections = 800;            -- 原值记录后调整
SET PERSIST thread_cache_size = 64;

-- InnoDB IO 吞吐（SSD 上调）
SET PERSIST innodb_io_capacity = 2000;
SET PERSIST innodb_io_capacity_max = 4000;

-- 验证
SHOW VARIABLES LIKE 'max_connections';
SHOW VARIABLES LIKE 'thread_cache_size';
SHOW VARIABLES LIKE 'innodb_io_capacity%';
```
**回滚**: `SET PERSIST <param> = <原值>;`

### 静态参数（落盘 my.cnf，需重启生效）
```ini
# /etc/my.cnf  [mysqld] 段（修改前先备份）
innodb_buffer_pool_size = 8G        # 物理内存50-75%，需重启生效
innodb_buffer_pool_instances = 8
innodb_flush_log_at_trx_commit = 1  # 生产保持1
```
> 说明：innodb_buffer_pool_size 为静态参数，SET PERSIST 无效；必须落盘 my.cnf 并在维护窗口重启。回滚：恢复 my.cnf.bak 并重启。

## my.cnf 落盘步骤（参考）
```bash
cp /etc/my.cnf /etc/my.cnf.bak.$(date +%F)
# 编辑 [mysqld] 段追加/修改上述参数后保存
# 维护窗口重启：systemctl restart mysqld
```

## 变更后验证
```sql
SHOW VARIABLES LIKE 'innodb_buffer_pool_size';
SHOW VARIABLES LIKE 'max_connections';
SHOW STATUS LIKE 'Threads_created';   -- 应趋近于0（thread_cache生效）
SHOW GLOBAL STATUS LIKE 'Innodb_buffer_pool_wait_free';
```

## 异常处理
- 参数值非法（如 buffer pool 超内存）时拒绝并提示。
- 单条 SET PERSIST 失败返回结构化错误，不暴露原始报错栈；已生效参数按回滚方案恢复。
