---
name: "db-mysql-clone-prep-check"
description: "MySQL实例克隆前置预检与方案技能（只读）。核心能力：执行克隆可行性只读预检（源/目标版本一致性、平台与架构兼容性、Clone插件状态、磁盘空间余量、捐赠方活跃事务与GTID/MGR兼容性），并输出Clone插件安装、克隆参数调优的参考命令与步骤。适用场景：克隆/复制实例、新增MGR节点、重建从库前的可行性评估与准备。禁用场景：不执行CLONE INSTANCE/CLONE LOCAL、不实际安装插件、不创建/授权账号、不修改任何参数、不复制任何数据；插件安装与参数调优命令仅输出供人工执行，本技能不直接执行。"
version: "v1.0.0"
tags: db-ops
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "待克隆/目标MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "donor_host"
    type: "string"
    required: false
    default: ""
    desc: "捐赠方（源）实例地址（可选，用于双端兼容性检查）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 实例克隆前置预检与方案

> 本技能执行克隆可行性只读预检，并输出 Clone 插件安装、克隆参数调优的参考命令。本技能为 query 级，不执行任何写操作，自包含。

## 核心能力
- 单一职责：克隆前置预检 + 参考命令输出（只读）。

## 适用场景
- 计划克隆/复制实例、新增 MGR 节点、重建从库前的可行性评估与准备。

## 禁用场景 / 安全边界
- 不执行 CLONE INSTANCE / CLONE LOCAL、不实际安装插件、不创建或授权账号、不修改任何参数、不复制任何数据。
- Clone 插件安装与参数调优命令仅作为参考输出，由 DBA 在变更流程中人工执行；单次执行耗时 ≤3s。

## 预检推理链

```
用户计划克隆/复制实例 或 新增MGR节点/重建从库
    |
    v
[步骤1] 版本一致性检查 → Donor 与 Recipient 是否同为 >= 8.0.17 且版本一致
    | 不一致 → 预检不通过，建议改用逻辑备份(mysqldump/mydumper)
    v
[步骤2] 平台与架构兼容性 → OS / 机器架构是否一致
    | 不一致 → 预检不通过，Clone 要求同平台同架构
    v
[步骤3] Clone 插件状态 → 双方 PLUGIN_STATUS 是否为 ACTIVE
    | 未安装 → 预检告警，需DBA人工安装（参考命令见下文）
    v
[步骤4] 磁盘空间余量 → Recipient 剩余空间是否 >= Donor 数据量 x 1.2
    | 不足 → 预检不通过，需扩容
    v
[步骤5] 捐赠方活跃事务 / 大事务检查 → 是否处于低峰期
    v
[步骤6] GTID 与 MGR 状态检查 → 复制兼容性评估
    v
[步骤7] 生成预检报告（通过/不通过 + 风险清单）
```

## 只读预检查询

```sql
-- 版本一致性
SELECT VERSION();

-- 平台与架构兼容性
SHOW VARIABLES LIKE 'version_compile_os';
SHOW VARIABLES LIKE 'version_compile_machine';

-- Clone 插件状态
SELECT PLUGIN_NAME, PLUGIN_STATUS, PLUGIN_VERSION
FROM information_schema.PLUGINS WHERE PLUGIN_NAME = 'clone';

-- 磁盘空间余量（数据量估算，需结合 OS df 判断）
SELECT ROUND(SUM(data_length + index_length) / 1024 / 1024 / 1024, 2) AS donor_size_gb
FROM information_schema.tables
WHERE table_schema NOT IN ('information_schema','mysql','performance_schema','sys');

-- 捐赠方活跃事务
SELECT COUNT(*) AS active_trx,
       MAX(TIMESTAMPDIFF(SECOND, trx_started, NOW())) AS max_trx_seconds
FROM information_schema.innodb_trx WHERE trx_state = 'RUNNING';

-- GTID 与 MGR 状态
SELECT @@gtid_mode, @@enforce_gtid_consistency;
SHOW MASTER STATUS;
SELECT MEMBER_HOST, MEMBER_PORT, MEMBER_STATE, MEMBER_ROLE
FROM performance_schema.replication_group_members;
```

## 参考命令（仅输出，不执行）

> 以下命令由 DBA 在合规变更流程中人工执行，本技能仅生成与展示。

```sql
-- Clone 插件安装（参考）
INSTALL PLUGIN clone SONAME 'mysql_clone.so';
SELECT PLUGIN_NAME, PLUGIN_STATUS FROM information_schema.PLUGINS WHERE PLUGIN_NAME = 'clone';
-- SET PERSIST clone = 'ON';  -- 8.0 持久化（重启后自动加载）
-- 回滚: UNINSTALL PLUGIN clone;

-- 克隆参数调优（参考）
SHOW VARIABLES LIKE 'clone%';
-- SET GLOBAL clone_buffer_size = 16777216;
-- SET GLOBAL clone_max_concurrency = 8;
-- SET GLOBAL clone_max_network_bandwidth = 104857600;  -- 限速避免影响生产
-- SET GLOBAL clone_valid_donor_list = '192.168.1.10:3306,192.168.1.11:3306';
-- 回滚: 将对应参数恢复为原值

-- 实际克隆（参考，需人工在目标实例执行）
-- CLONE INSTANCE FROM 'user'@'donor_host':3306 IDENTIFIED BY 'password';
```

## 预检报告模板

```
=== 克隆前置预检报告 ===
- 版本一致性：Donor X / Recipient Y  [通过/不通过]
- 平台兼容：OS/arch  [通过/不通过]
- 插件状态：Donor ACTIVE / Recipient ACTIVE  [通过/告警]
- 磁盘空间：Donor 数据量 A GB，Recipient 需 >= A*1.2 GB  [通过/不通过]
- 活跃事务：Donor N 个（建议 < 5）  [通过/告警]
- GTID/MGR：gtid_mode=ON，MGR 成员状态 ONLINE  [通过/告警]
结论：通过 / 不通过（不通过项需先解决）
```

## 异常处理
- 统一入口封装异常捕获，返回结构化错误（错误码+中文说明），不暴露原始堆栈。
- 连接失败：返回无法连接实例提示；权限不足：返回缺少查询权限提示。
