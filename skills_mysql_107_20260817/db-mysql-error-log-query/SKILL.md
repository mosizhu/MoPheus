---
name: "db-mysql-error-log-query"
description: "MySQL 错误日志（error log）只读查询与异常分析技能。核心能力：定位并读取 MySQL 错误日志路径、解析启动/关闭/崩溃/InnoDB/主从复制等错误与告警条目、聚合近期关键异常并给出初步处置方向（如崩溃恢复、表损坏修复、复制错误排查）。适用场景：实例启动失败、异常重启、InnoDB 报错、主从复制中断、OOM/磁盘异常等故障排查时，作为首要日志取证入口触发。禁用场景：不修改任何参数或数据、不执行实例启停、不清理或截断错误日志文件、不自动执行修复操作，仅输出日志内容与建议命令；审计合规类日志移交 log-audit-show，慢查询日志移交 slow-query-find/slow-log-switch，binlog 分析移交 binlog-analysis。"
version: "v1.0.0"
tags: "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL实例地址（host:port）"
  - name: "log_path"
    type: "string"
    required: false
    default: ""
    desc: "错误日志文件路径，缺省时按 @@log_error 自动探测"
  - name: "lines"
    type: "integer"
    required: false
    default: 200
    desc: "回看最近行数，默认200"
  - name: "keyword"
    type: "string"
    required: false
    default: ""
    desc: "按关键字过滤（如 Aborting/InnoDB/timeout/replication）"
support_db: "mysql"
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 错误日志查询与分析

本技能为只读查询技能，定位并读取 MySQL 错误日志，解析崩溃、InnoDB、复制等关键错误与告警，聚合近期异常并给出初步处置方向。轻量化、通用化、不依赖其他 Skill、不执行任何写操作。

## 核心能力
- 只读定位错误日志路径并读取、过滤、聚合关键异常条目
- 对崩溃/InnoDB/复制类错误给出初步处置方向（仅建议，不执行）

## 适用场景
- 实例启动失败、异常重启、OOM、磁盘异常时的首要日志取证
- InnoDB 报错、主从复制中断等故障的根因线索定位

## 禁用场景 / 安全边界
- 不修改任何参数或数据、不执行实例启停、不清理或截断错误日志文件
- 不自动执行任何修复操作，仅输出日志内容与建议命令
- 审计合规类日志移交 log-audit-show；慢查询日志移交 slow-query-find/slow-log-switch；binlog 分析移交 binlog-analysis
- 仅按需手动触发，低耦合、自包含

## 一、定位错误日志路径（只读）

```sql
-- 查询错误日志配置路径（无路径时默认输出到 stderr/控制台）
SHOW VARIABLES LIKE 'log_error';
-- 查询错误日志详细级别
SHOW VARIABLES LIKE 'log_error_verbosity';
-- 查询错误日志时间戳时区
SHOW VARIABLES LIKE 'log_timestamps';
```

> 若 @@log_error 为空或指向 stderr，需结合操作系统日志（如 journalctl -u mysqld / /var/log/messages）定位，本技能仅给出查看建议，不读取系统日志文件。

## 二、关键异常模式识别推理链

```
用户报告实例异常
    |
    v
[步骤1] 读取错误日志末尾 → 定位最近致命错误（[ERROR] / Aborting）
    | 发现 "Aborting" → 实例崩溃/被关闭，进入步骤2
    | 未发现 → 检查 [Warning] 与运行态（见步骤4）
    v
[步骤2] 识别崩溃类型 → 给出初步方向
    | InnoDB: "Database page corruption" → 疑似页损坏，建议强制恢复/从库重建
    | "Out of memory" → 疑似 OOM，建议核查 buffer pool 与系统内存
    | "Disk full" → 转交磁盘满应急（db-mysql-disk-full-triage）
    v
[步骤3] 关联复制错误 → 定位复制中断根因
    | "Slave SQL thread ... error" → 给出复制修复方向（db-mysql-replica-repair-plan）
    v
[步骤4] 聚合 [Warning] → 输出需关注的潜在风险清单
```

## 三、高频错误速查表

| 错误关键字 | 典型含义 | 本技能给出的初步处置方向 |
|-----------|---------|----------------------|
| [ERROR] Aborting / Shutting down | 实例异常退出 | 核查崩溃前最后 N 条日志，结合系统日志确认 OOM/信号 |
| InnoDB: Database page corruption | 数据页损坏 | 评估 innodb_force_recovery 只读导出或从库重建（高危，移交人工） |
| InnoDB: Unable to lock ./ibdata1 | 多实例文件/端口冲突 | 核查是否重复启动、datadir 是否被其他进程占用 |
| [ERROR] Failed to open ... binlog | binlog 缺失/损坏 | 核查 binlog 保留与磁盘，复制场景转 replica-repair-plan |
| Error_code: 1032/1062 (replication) | 从库行不存在/主键冲突 | 给出跳过或重做策略方向（replica-repair-plan） |
| [Warning] Insecure configuration | 不安全配置 | 移交安全域 password-check / permission-scan / port-check |

## 四、只读读取与过滤建议命令（由人工在主机执行，本技能不读取文件）

```bash
# 查看日志末尾（替换实际路径）
tail -n 200 /var/log/mysqld.log
# 按严重级别过滤
grep -E "\[ERROR\]|Aborting" /var/log/mysqld.log | tail -n 50
# 按关键字过滤（如复制/InnoDB）
grep -iE "replication|innodb" /var/log/mysqld.log | tail -n 50
```

## 五、异常处理与边界
- 无法连接实例时直接返回连接错误信息，不输出数据库原始异常堆栈
- 错误日志路径不可读时不读取系统文件，仅输出 @@log_error 探测结果与人工查看建议
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用
- 所有处置均为建议命令，不自动执行修复、不修改数据
