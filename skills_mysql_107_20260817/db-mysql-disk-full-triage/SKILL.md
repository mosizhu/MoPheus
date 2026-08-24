---
name: "db-mysql-disk-full-triage"
description: "MySQL 磁盘空间满/即将满的应急根因排查与止血建议技能。核心能力：只读采集数据目录占用、各库表空间大小、binlog 体积与保留、undo/redo/临时表空间膨胀、慢查询与通用日志占用，定位磁盘满的首要贡献者，并给出分级应急止血建议（purge binlog、清理临时文件、归档/瘦身大表、扩容）与安全命令。适用场景：实例报磁盘空间不足、写入失败（Disk full）、监控磁盘使用率告警、或预防性容量风险评估时触发。禁用场景：不执行任何删除/截断/归档等写操作（仅输出诊断结论与建议命令，由人工授权后执行）、不调整实例参数；被动容量快照查询归 capacity-status-query，容灾与扩容整体方案归 disaster-recovery/capacity-plan。"
version: "v1.0.0"
tags: "db-query"
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL实例地址（host:port）"
  - name: "threshold_pct"
    type: "integer"
    required: false
    default: 85
    desc: "磁盘使用率预警阈值百分比，默认85"
  - name: "top_n"
    type: "integer"
    required: false
    default: 10
    desc: "返回空间占用最大的库表数量，默认10"
support_db: "mysql"
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-17"
---

# MySQL 磁盘空间满应急排查与止血建议

本技能为只读诊断技能，定位磁盘空间满/即将满的首要贡献者（数据表、binlog、undo/redo、临时文件、日志），并给出分级应急止血建议与安全命令。轻量化、通用化、不依赖其他 Skill、不执行任何写操作。

## 核心能力
- 只读采集数据目录、库表空间、binlog、undo/redo、临时与日志文件占用
- 定位磁盘满首要贡献者并给出分级止血建议（仅建议，不执行）

## 适用场景
- 实例报磁盘空间不足、写入失败（Disk full）、监控磁盘使用率告警
- 预防性容量风险评估与空间贡献者排位

## 禁用场景 / 安全边界
- 不执行任何删除/截断/归档等写操作，仅输出诊断结论与建议命令
- 不调整实例参数；被动容量快照查询归 capacity-status-query
- 容灾与扩容整体方案归 disaster-recovery / capacity-plan
- 仅按需手动触发，低耦合、自包含

## 一、磁盘满根因定位推理链

```
磁盘空间告警/写入失败
    |
    v
[步骤1] 采集数据目录总占用 → 判断是否接近阈值（threshold_pct）
    | 未超阈值 → 输出趋势预警，建议扩容评估
    | 已超阈值 → 继续定位贡献者
    v
[步骤2] 排位空间贡献者：binlog / 大表 / undo / redo / tmp / 日志
    | binlog 占比高 → 进入步骤3（purge 建议）
    | 单表过大 → 进入步骤4（归档/瘦身建议）
    | undo/redo/tmp 膨胀 → 进入步骤5
    v
[步骤3] 给出 binlog 清理/缩短保留建议（PURGE BINARY LOGS / 调小保留）
    v
[步骤4] 给出大表归档/分区裁剪/OPTIMIZE 建议（高危，转人工+维护窗口）
    v
[步骤5] 给出临时文件清理、undo 截断（重启）、redo 调整建议
```

## 二、只读空间采集

```sql
-- 数据目录与基础路径
SHOW VARIABLES LIKE 'datadir';
SHOW VARIABLES LIKE 'tmpdir';
SHOW VARIABLES LIKE 'log_bin_basename';
SHOW VARIABLES LIKE 'innodb_data_home_dir';
SHOW VARIABLES LIKE 'innodb_log_group_home_dir';

-- 各库空间占用排位
SELECT table_schema,
       ROUND(SUM(data_length + index_length) / 1024 / 1024, 2) AS size_mb
FROM information_schema.tables
GROUP BY table_schema
ORDER BY size_mb DESC
LIMIT <top_n>;

-- 单实例内空间最大的表排位
SELECT table_schema, table_name,
       ROUND((data_length + index_length) / 1024 / 1024, 2) AS size_mb
FROM information_schema.tables
ORDER BY size_mb DESC
LIMIT <top_n>;

-- binlog 体积与保留
SHOW BINARY LOGS;
SHOW VARIABLES LIKE 'expire_logs_days';
SHOW VARIABLES LIKE 'binlog_expire_logs_seconds';

-- InnoDB 表空间与临时表
SELECT * FROM information_schema.innodb_tablespaces ORDER BY file_size DESC LIMIT <top_n>;
SHOW STATUS LIKE 'Created_tmp_disk_tables';
```

> 文件系统级占用（datadir 所在挂载点使用率）建议在主机执行：`df -h <datadir>`、`du -sh <datadir>/*`，本技能仅输出建议命令。

## 三、分级止血建议（仅输出命令，人工授权后执行）

| 贡献者 | 止血命令（建议） | 风险等级 | 说明 |
|--------|----------------|---------|------|
| binlog 堆积 | `PURGE BINARY LOGS BEFORE NOW() - INTERVAL 1 DAY;` 或调小 `binlog_expire_logs_seconds` | 低（需确认无从库依赖） | 复制场景先确认 `SHOW REPLICA STATUS` 已应用 |
| 临时文件 | 清理 `tmpdir` 下孤儿临时表（主机层，人工确认） | 中 | 仅删已断开连接的孤儿文件 |
| 大表膨胀 | 归档历史数据 / 分区裁剪 / `OPTIMIZE TABLE`（维护窗口） | 高 | 大表操作锁表或耗时，转人工 |
| undo 膨胀 | 启用 `innodb_undo_log_truncate` 或重启截断 | 中 | 需维护窗口 |
| 慢/通用日志过大 | 轮转或关闭通用日志（slow-log-switch 控制慢日志） | 低 | 不删业务数据 |

## 四、异常处理与边界
- 实例不可达时返回连接错误信息，不输出原始异常堆栈
- 所有止血均为建议命令，不自动执行删除/截断/归档
- 单次执行耗时 ≤3s，无第三方依赖、无外部资源引用
- 容量历史趋势与扩容方案归 capacity-status-query / capacity-plan / disaster-recovery
