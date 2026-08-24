---
name: "db-yashandb-inspect"
description: "YashanDB 日常只读健康巡检技能。核心能力：以严格只读方式对 YashanDB 数据库/实例做日常健康巡检，覆盖数据库/实例状态、数据文件与空间、无效对象、诊断事件、归档与主备状态、备份历史、当前会话等维度，依据 YashanDB 官方动态视图与字典视图字段直接采集当前状态，输出总体状态、异常项、证据、风险等级（正常/关注/异常/严重）与处理建议。所有判定基于实际状态、组织阈值或明确证据，不杜撰 YashanDB 官方不存在的固定阈值；'无记录'必须结合是否启用归档、是否配置主备、是否有备份策略等上下文解释，不直接判异常。适用场景：日常健康巡检、交付前检查、周期性健康评估、异常项快速定位。禁用场景：本技能严格只读（safe_level=query），不执行 DDL/DML、不 ALTER SYSTEM/ALTER DATABASE/ALTER SESSION、不 STARTUP/SHUTDOWN、不 KILL SESSION、不 COMMIT/ROLLBACK、不 BACKUP/RESTORE/RECOVER、不执行归档切换与清理、不修改数据文件、不编译/删除对象、不 switchover/failover/repair、不修改参数、不自动修复/自动调优、不执行 yasboot/systemctl/df/du/ps/cat 等 OS 命令；本技能定位为'日常健康巡检'，不做深度性能诊断（交由 db-yashandb-diagnose-perf）、不深度分析高负载 SQL（交由 db-yashandb-diagnose-slow-query）、不分析历史性能区间（交由 db-yashandb-diagnose-awr）、不解析死锁 trace（交由 db-yashandb-diagnose-deadlock）。"
version: "v1.0.1"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "YashanDB 实例地址（host:port）"
  - name: "top_n"
    type: "integer"
    required: false
    default: 20
    desc: "TOP N 数量（异常对象 / 诊断事件 / 归档记录 / 当前会话等排名），默认 20"
  - name: "check_focus"
    type: "string"
    required: false
    default: "all"
    desc: "巡检重点：all（综合）/ status（数据库/实例状态）/ datafile（数据文件与空间）/ invalid_objects（无效对象）/ incident（诊断事件）/ archive（归档状态）/ ha（主备/HA）/ backup（备份历史）/ session（当前会话）"
support_db: yashandb
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-20"
---

# YashanDB 日常只读健康巡检

本技能为**严格只读**的日常健康巡检技能，对 YashanDB 数据库/实例做综合体检式健康巡检，从数据库/实例状态、数据文件与空间、无效对象、诊断事件、归档与主备状态、备份历史、当前会话等维度只读采集当前状态，输出总体状态、异常项、证据、风险等级（正常 / 关注 / 异常 / 严重）与处理建议。本技能不执行任何会改变数据库、会话、事务、参数、文件、对象或集群角色的操作。

> **定位说明**：
> - 本 Skill 为"**日常健康巡检**"，不是深度性能诊断、不是高负载 SQL 分析、不是历史性能区间分析、不是死锁 trace 解析。
> - **不替代**综合性能诊断（`db-yashandb-diagnose-perf`）、慢查询深度诊断（`db-yashandb-diagnose-slow-query`）、AWR 区间分析（`db-yashandb-diagnose-awr`）、死锁 trace 解析（`db-yashandb-diagnose-deadlock`）等专项 Skill。
> - 本 Skill 基于**当前时间点**的动态视图与字典视图采集，反映的是数据库/实例当前状态，不分析历史区间、不做累计统计的速率换算、不深度解析 trace。
> - 发现性能 / SQL / 区间 / 死锁类问题后，建议进入对应专项 Skill 做深度诊断。

---

## 核心能力
- **数据库 / 实例状态巡检**：查询 `V$DATABASE`（`DATABASE_NAME` / `DATABASE_ROLE` / `LOG_MODE` / `OPEN_MODE` / `STATUS` / `PROTECTION_MODE` / `PROTECTION_LEVEL` / `SWITCHOVER_STATUS` / `CURRENT_SCN` / `FLASHBACK_ON` / `GUARD_STATUS`）/ `V$INSTANCE`（`STATUS` / `VERSION` / `STARTUP_TIME` / `HOST_NAME` / `INSTANCE_NUMBER` / `INSTANCE_NAME` / `INSTANCE_ROLE` / `DATABASE_STATUS` / `PARALLEL`）/ `GV$INSTANCE`（集群范围：`INST_ID` / `GROUP_ID` / `GROUP_NODE_ID` 等）确认版本、角色、状态、启动时间、实例/节点信息；部署模式来源于环境/拓扑/平台连接信息，**不凭 `INSTANCE_NUMBER` 反推**
- **数据文件与空间巡检**：查询 `V$DATAFILE`（官方字段：`ID` / `NAME` / `TS#` / `BLOCKS` / `BLOCK_SIZE` / `BYTES` / `STATUS`（online/offline/recover）/ `RELATIVE_FNO` / `AUTO_EXTEND` / `NEXT_SIZE` / `MAX_SIZE` / `FREE_BLOCKS` / `DISK_BYTES` / `CREATION_TIME`），检查 offline / recover 文件、空间使用情况，结合 `BYTES` / `FREE_BLOCKS` / `BLOCK_SIZE` / `AUTO_EXTEND` / `MAX_SIZE` 综合判断空间风险，**不硬编码"90%=严重"等 YashanDB 官方不存在的固定阈值**
- **无效对象巡检**：查询 `DBA_OBJECTS`（官方字段：`OWNER` / `OBJECT_NAME` / `OBJECT_ID` / `OBJECT_TYPE`（VARCHAR(18)，取值采用数字编码表示对象类型）/ `STATUS`（VALID/INVALID）/ `DATABASE_MAINTAINED`（Y/N）/ `CREATED` / `LAST_DDL_TIME`）筛选 `STATUS='INVALID'` 对象，区分用户对象（`DATABASE_MAINTAINED='N'`）与系统对象（`DATABASE_MAINTAINED='Y'`），**只报告，不自动 COMPILE / DROP**
- **诊断事件巡检**：查询 `V$DIAG_INCIDENT`（官方字段：`INCIDENT_ID` / `PROBLEM_ID` / `SESSION_ID` / `CREATE_TIME` / `FLOOD_CONTROL_NUMBER` / `ERROR_NUMBER` / `ERROR_ARGUMENT` / `ERROR_COMMENTS` / `ERROR_MESSAGE`）查看已有事件，**只报告，不执行 DUMP 或修复**
- **归档状态巡检**：查询 `V$ARCHIVED_LOG`（官方字段：`NAME` / `SEQUENCE#` / `THREAD#` / `FIRST_CHANGE#` / `FIRST_TIME` / `NEXT_CHANGE#` / `NEXT_TIME` / `BLOCKS` / `BLOCK_SIZE` / `COMPLETION_TIME` / `STATUS`（A=Available）/ `ARCHIVED` / `DELETED` / `REGISTRAR` / `COMPRESSED`；**`BACKUP_COUNT` 自 23.4.2 起新增到 `V$ARCHIVED_LOG` / `GV$ARCHIVED_LOG`，< 23.4.2 不假设存在**）/ `GV$ARCHIVED_LOG`，只查询必要的最近记录，**不执行归档、清理或备份命令**
- **主备 / HA 巡检**：先通过 `V$DATABASE.DATABASE_ROLE` 与环境 / 拓扑信息确认当前节点角色，再按角色选择视图：
  - **主库侧**（`DATABASE_ROLE=PRIMARY`，且配置下游备库）：查询 `V$ARCHIVE_DEST_STATUS` / `GV$ARCHIVE_DEST_STATUS`（官方字段：`DEST_ID` / `DEST_NAME` / `CONNECTION`（CONNECTED/DISCONNECTED）/ `PEER_ADDR` / `STATUS`（NORMAL/PENDING/NEED REPAIR/UNKNOWN）/ `DATABASE_MODE` / `RECEIVED_SEQ#` / `APPLIED_SEQ#` / `SYNCHRONIZED`（YES/NO）/ `GAP_STATUS`（NO GAP/HAS GAP）/ `DISCONNECT_TIME` / `DB_UNIQUE_NAME`），检查下游备库状态；级联备场景中，上级备库若存在下游级联备，也可通过该视图查看其下游备库
  - **备库侧**（`DATABASE_ROLE=STANDBY` / `LOGICAL STANDBY`）：查询 `V$REPLICATION_STATUS` / `GV$REPLICATION_STATUS`（官方字段：`THREAD#` / `CONNECTION`（CONNECTED/DISCONNECTED）/ `STATUS`（NORMAL/NEED REPAIR）/ `PEER_ROLE` / `PEER_MODE` / `PEER_ADDR` / `PEER_POINT` / `PEER_LFN` / `RECEIVED_POINT` / `RECEIVED_LFN` / `APPLIED_POINT` / `APPLIED_LFN` / `TRANSPORT_LAG`（毫秒）/ `APPLY_LAG`（毫秒）/ `APPLY_FINISH_TIME`（毫秒）/ `GAP_SEQ#`（0=无 GAP）/ `ERROR` / `TIME_SINCE_LAST_MSG`（秒）），检查自身与上游主库的 redo 传输 / 回放状态；若该备库同时是级联备的上级节点，可再使用 `V$ARCHIVE_DEST_STATUS` 检查其下游级联备
  - `DISCONNECTED` / `NEED REPAIR` / `HAS GAP` / `GAP_SEQ# != 0` 应报告风险
  - `TRANSPORT_LAG` / `APPLY_LAG` 只报告实际值及相对情况，**没有组织 SLA 或明确基线时不得硬编码"超过 X ms 就是异常"**
  - **`V$ARCHIVE_DEST_STATUS` 无记录不仅可能意味着"未配置备库"，还可能因为当前连接的是一个没有下游备库的普通备库**，不得仅凭该视图无记录判断是否存在主备环境；**`V$REPLICATION_STATUS` 在主库侧没有备库侧记录，不能直接判数据库异常**；必须结合 `DATABASE_ROLE` + 环境 / 拓扑关系 + 当前查询所在节点角色解释
- **备份历史巡检**：以 `DBA_BACKUP_SET` 作为全库 FULL / INCREMENTAL 备份历史的主要检查来源（官方字段：`RECID#` / `START_TIME` / `COMPLETION_TIME` / `TYPE`（FULL/INCREMENTAL）/ `INCREMENT_LEVEL`（0/1）/ `INCREMENT_ID#` / `PATH` / `TAG` / `BS_KEY` / `INPUT_BYTES` / `OUTPUT_BYTES` / `COMPRESS_ALGO` / `ENCRYPT_ALGO` / `CHECKPOINT_TIME` / `CHECKPOINT_SCN`），关注最近备份时间、类型、全量/增量等；如确有归档备份历史巡检需求，可只读补充查询 `DBA_ARCHIVE_BACKUPSET`；如确有表空间 / 数据文件备份巡检需求，可只读补充查询 `DBA_DATAFILE_BACKUPSET`；**如果没有用户或公司备份 SLA，不硬编码"超过几天就是严重异常"**
- **当前会话巡检**：查询 `V$SESSION`（官方字段：`SID` / `SERIAL#` / `USERNAME` / `STATUS`（ACTIVE/INACTIVE/KILLED）/ `SQL_ID` / `PREV_SQL_ID` / `WAIT_EVENT` / `WAIT_CLASS` / `EXEC_START_TIME` / `LAST_CALL_ET` / `PROGRAM` / `OSUSER` / `MACHINE` / `IP_ADDRESS` / `TYPE` / `LOGON_TIME`）做轻量健康检查：USER / ACTIVE / KILLED 会话、长时间活跃候选等；**`LAST_CALL_ET` 沿用已完成 Skill 的正确语义**（23.4.14+ `STATUS=ACTIVE` 时表示会话活跃持续时间，**不等于当前 SQL 精确执行时长**），优先展示 `EXEC_START_TIME`
- **风险分级与证据链**：基于实际状态、组织阈值或明确证据，统一采用"正常 / 关注 / 异常 / 严重"分级，区分事实 / 推断 / 待确认；"无记录"必须结合上下文解释
- **部署模式适配**：依据官方语义区分 V$（当前实例节点）/ GV$（全局/实例维度，按部署形态不同语义有别）/ DV$（仅分布式部署汇聚），不把不同作用域数据直接相加

## 适用场景
- YashanDB 数据库 / 实例日常健康巡检
- 交付前 / 上线前健康检查
- 周期性健康评估与异常项快速定位
- 主备 / HA 状态、归档状态、备份历史的快速核查

## 禁用场景 / 安全边界
- **严格只读**：仅做查询与巡检，输出建议不执行变更
- 不执行 DDL / DML
- 不执行 `ALTER SYSTEM` / `ALTER DATABASE` / `ALTER SESSION`
- 不执行 `STARTUP` / `SHUTDOWN`
- 不 KILL SESSION（不执行 `ALTER SYSTEM KILL SESSION` / `DISCONNECT SESSION`）
- 不执行 `COMMIT` / `ROLLBACK`
- 不执行 `BACKUP` / `RESTORE` / `RECOVER`
- 不执行归档切换与清理（不执行 `ALTER SYSTEM SWITCH LOGFILE` / `ALTER SYSTEM ARCHIVE LOG` / 归档清理）
- 不修改数据文件（不 `ALTER TABLESPACE ... ADD/DROP/RESIZE DATAFILE`、不 `ALTER DATABASE DATAFILE ...`）
- 不编译 / 删除对象（不执行 `ALTER ... COMPILE`、不 `DROP` 任何对象）
- 不执行 `switchover` / `failover` / `repair`（不执行 `ALTER DATABASE ... TO STANDBY/PRIMARY`、不执行备库重建）
- 不修改参数（不执行 `ALTER SYSTEM SET` / `ALTER SESSION SET`）
- 不自动修复 / 自动调优
- **不执行 OS 命令**（不调用 `yasboot` / `systemctl` / `df` / `du` / `ps` / `cat` 等）
- 不调用其它 Skill、仅按需手动触发，单次执行耗时 ≤3s

---

## 一、推理框架：日常健康巡检链

```
用户要求做日常健康巡检 / 交付前检查 / 周期性健康评估
    |
    v
[1] 数据库 / 实例状态确认
    | V$DATABASE（DATABASE_NAME / DATABASE_ROLE / LOG_MODE / OPEN_MODE / STATUS / PROTECTION_MODE / SWITCHOVER_STATUS / CURRENT_SCN / FLASHBACK_ON / GUARD_STATUS）
    | V$INSTANCE（STATUS / VERSION / STARTUP_TIME / HOST_NAME / INSTANCE_NUMBER / INSTANCE_NAME / INSTANCE_ROLE / DATABASE_STATUS / PARALLEL）
    | GV$INSTANCE（集群范围：INST_ID / GROUP_ID / GROUP_NODE_ID 等）
    | 确认版本、角色（PRIMARY/STANDBY/LOGICAL STANDBY）、状态（OPEN/MOUNTED/STARTED/CLOSED/OPEN UPGRADE）、启动时间、实例/节点信息
    | 数据库 STATUS（NORMAL/NEED REPAIR/REDO MISMATCH/ABNORMAL）异常应报告风险
    | LOG_MODE=NOARCHIVELOG 不直接判异常（需结合是否配置主备、是否有备份策略）
    | 部署模式来源于环境/拓扑/平台连接信息，不凭 INSTANCE_NUMBER 反推
    v
[2] 数据文件与空间巡检
    | V$DATAFILE（ID/NAME/TS#/BLOCKS/BLOCK_SIZE/BYTES/STATUS/RELATIVE_FNO/AUTO_EXTEND/NEXT_SIZE/MAX_SIZE/FREE_BLOCKS/DISK_BYTES/CREATION_TIME）
    | STATUS=offline 应报告异常（数据文件不可用）
    | STATUS=recover 应报告异常 / 需恢复（数据文件不可用，需要恢复；本 Skill 只报告，不执行 RECOVER）
    | 空间风险需结合 BYTES / FREE_BLOCKS / BLOCK_SIZE / AUTO_EXTEND / MAX_SIZE 综合判断
    | 不硬编码"90%=严重"等 YashanDB 官方不存在的固定阈值
    | AUTO_EXTEND=OFF 且剩余空间较少 → 关注；AUTO_EXTEND=ON 且 MAX_SIZE 充足 → 可缓解
    v
[3] 无效对象巡检
    | DBA_OBJECTS（OWNER/OBJECT_NAME/OBJECT_ID/OBJECT_TYPE/STATUS/DATABASE_MAINTAINED/CREATED/LAST_DDL_TIME）
    | STATUS='INVALID' 筛选；区分 DATABASE_MAINTAINED='N'（用户对象）与 'Y'（系统对象）
    | 只报告，不自动 COMPILE / DROP
    v
[4] 诊断事件巡检
    | V$DIAG_INCIDENT（INCIDENT_ID/PROBLEM_ID/SESSION_ID/CREATE_TIME/FLOOD_CONTROL_NUMBER/ERROR_NUMBER/ERROR_ARGUMENT/ERROR_COMMENTS/ERROR_MESSAGE）
    | 只报告已有事件，不执行 DUMP 或修复
    | 配合 V$DATABASE.STATUS=ABNORMAL 等异常状态做证据关联
    v
[5] 归档状态巡检
    | V$ARCHIVED_LOG（NAME/SEQUENCE#/THREAD#/FIRST_CHANGE#/FIRST_TIME/NEXT_CHANGE#/NEXT_TIME/BLOCKS/BLOCK_SIZE/COMPLETION_TIME/STATUS/ARCHIVED/DELETED/REGISTRAR/COMPRESSED）
    | BACKUP_COUNT 自 23.4.2 起新增到 V$ARCHIVED_LOG / GV$ARCHIVED_LOG，< 23.4.2 不假设存在
    | BACKUP_COUNT 只表示归档日志已备份次数，不能单独代表整体数据库备份策略健康
    | GV$ARCHIVED_LOG（集群范围）
    | 只查询必要的最近记录，不执行归档、清理或备份命令
    | V$DATABASE.LOG_MODE=NOARCHIVELOG 时归档视图无记录属正常，不判异常
    v
[6] 主备 / HA 巡检（先确认当前节点角色，再按角色选择视图）
    | 第一步：通过 V$DATABASE.DATABASE_ROLE 与环境 / 拓扑信息确认当前节点角色
    |   - DATABASE_ROLE=PRIMARY → 当前节点为主库
    |   - DATABASE_ROLE=STANDBY / LOGICAL STANDBY → 当前节点为备库
    |
    | 第二步（主库侧，DATABASE_ROLE=PRIMARY 且配置下游备库）：
    |   V$ARCHIVE_DEST_STATUS / GV$ARCHIVE_DEST_STATUS
    |   - CONNECTION（CONNECTED / DISCONNECTED）
    |   - STATUS（NORMAL / PENDING / NEED REPAIR / UNKNOWN）
    |   - SYNCHRONIZED（YES / NO）
    |   - GAP_STATUS（NO GAP / HAS GAP）
    |   - DATABASE_MODE / RECEIVED_SEQ# / APPLIED_SEQ# / DB_UNIQUE_NAME / DISCONNECT_TIME
    |   检查下游备库状态；级联备场景中，上级备库若存在下游级联备，也可通过该视图查看其下游备库
    |   DISCONNECTED / NEED REPAIR / HAS GAP 应报告风险
    |
    | 第三步（备库侧，DATABASE_ROLE=STANDBY / LOGICAL STANDBY）：
    |   V$REPLICATION_STATUS / GV$REPLICATION_STATUS
    |   - THREAD# / CONNECTION（CONNECTED / DISCONNECTED）/ STATUS（NORMAL / NEED REPAIR）
    |   - PEER_ROLE / PEER_MODE / PEER_ADDR / PEER_POINT / PEER_LFN
    |   - RECEIVED_POINT / RECEIVED_LFN / APPLIED_POINT / APPLIED_LFN
    |   - TRANSPORT_LAG（毫秒）/ APPLY_LAG（毫秒）/ APPLY_FINISH_TIME（毫秒）
    |   - GAP_SEQ#（0=无 GAP，非 0=存在 redo GAP）
    |   - ERROR / TIME_SINCE_LAST_MSG（秒）
    |   检查自身与上游主库的 redo 传输 / 回放状态
    |   若该备库同时是级联备的上级节点，可再使用 V$ARCHIVE_DEST_STATUS 检查其下游级联备
    |   DISCONNECTED / NEED REPAIR / GAP_SEQ# != 0 应报告风险
    |   TRANSPORT_LAG / APPLY_LAG 只报告实际值及相对情况，没有组织 SLA 或明确基线时不得硬编码"超过 X ms 就是异常"
    |
    | "无记录"特别修正：
    |   - V$ARCHIVE_DEST_STATUS 无记录不仅可能"未配置备库"，还可能因为当前连接的是没有下游备库的普通备库
    |   - V$REPLICATION_STATUS 在主库侧没有备库侧记录，不能直接判数据库异常
    |   - 必须结合 DATABASE_ROLE + 环境 / 拓扑关系 + 当前查询所在节点角色解释
    v
[7] 备份历史巡检
    | DBA_BACKUP_SET（RECID#/START_TIME/COMPLETION_TIME/TYPE/INCREMENT_LEVEL/INCREMENT_ID#/PATH/TAG/BS_KEY/INPUT_BYTES/OUTPUT_BYTES/COMPRESS_ALGO/ENCRYPT_ALGO/CHECKPOINT_TIME/CHECKPOINT_SCN）
    |   - DBA_BACKUP_SET.TYPE 仅 FULL / INCREMENTAL（全库备份主检查来源）
    |   - DBA_ARCHIVE_BACKUPSET：如确有归档备份巡检需求，可只读补充（字段以官方文档为准）
    |   - DBA_DATAFILE_BACKUPSET：如确有表空间 / 数据文件备份巡检需求，可只读补充（字段以官方文档为准）
    | 关注最近备份时间、类型、全量/增量等
    | 如果没有用户或公司备份 SLA，不硬编码"超过几天就是严重异常"
    v
[8] 当前会话巡检
    | V$SESSION（SID/SERIAL#/USERNAME/STATUS/SQL_ID/PREV_SQL_ID/WAIT_EVENT/WAIT_CLASS/EXEC_START_TIME/LAST_CALL_ET/PROGRAM/OSUSER/MACHINE/IP_ADDRESS/TYPE/LOGON_TIME）
    | USER / ACTIVE / KILLED 会话统计；长时间活跃候选
    | LAST_CALL_ET 沿用已完成 Skill 的正确语义（23.4.14+ ACTIVE 时表示会话活跃持续时间，不等于当前 SQL 精确执行时长），优先展示 EXEC_START_TIME
    | 只读分析，不 KILL
    v
[9] 综合结论与建议（参考，不执行）
    | 总体状态 + 异常项 + 证据 + 风险等级（正常/关注/异常/严重）+ 处理建议
    | 性能 / SQL / 区间 / 死锁类问题导向对应专项 Skill
```

---

## 二、风险分级与"无记录"特别要求（重要准确性约束）

> 本 Skill 的重要准确性要求：所有风险分级必须基于**实际状态**、**组织阈值**或**明确证据**判断，**不得凭空设计 YashanDB 官方不存在的固定阈值**。

### 2.1 风险分级

| 分级 | 含义 | 适用场景 |
|------|------|---------|
| 正常 | 状态符合预期，无异常 | `V$DATABASE.STATUS=NORMAL`、`V$INSTANCE.STATUS=OPEN`、`V$DATAFILE.STATUS=online`、主库侧 `V$ARCHIVE_DEST_STATUS` 中 `CONNECTION=CONNECTED` 且 `STATUS=NORMAL` 且 `SYNCHRONIZED=YES` 且 `GAP_STATUS=NO GAP`、备库侧 `V$REPLICATION_STATUS` 中 `CONNECTION=CONNECTED` 且 `STATUS=NORMAL` 且 `GAP_SEQ#=0`（仅当配置主备时）等 |
| 关注 | 状态偏离预期但未到异常，需结合上下文判断或持续观察 | `LOG_MODE=NOARCHIVELOG`（需结合是否配置主备、是否有备份策略）、`AUTO_EXTEND=OFF` 且剩余空间较少、最近一次全量备份距今较久（需结合组织 SLA）、存在少量 `INVALID` 用户对象、存在历史 `V$DIAG_INCIDENT` 事件但当前 `V$DATABASE.STATUS=NORMAL`、备库侧 `TRANSPORT_LAG` / `APPLY_LAG` 非零但无组织 SLA 基线（只报告实际值）等 |
| 异常 | 状态明显异常，需及时处理 | `V$DATABASE.STATUS` 为 `NEED REPAIR` / `REDO MISMATCH` / `ABNORMAL`、`V$DATAFILE.STATUS=offline`、`V$DATAFILE.STATUS=recover`、主库侧 `V$ARCHIVE_DEST_STATUS` 中 `CONNECTION=DISCONNECTED` 或 `STATUS=NEED REPAIR` 或 `GAP_STATUS=HAS GAP`、备库侧 `V$REPLICATION_STATUS` 中 `CONNECTION=DISCONNECTED` 或 `STATUS=NEED REPAIR` 或 `GAP_SEQ# != 0`（仅当配置主备时）等 |
| 严重 | 状态严重异常，可能影响业务连续性或数据安全 | `V$DATABASE.STATUS=ABNORMAL`、`V$INSTANCE.STATUS` 非 `OPEN`（如 `CLOSED` / `STARTED` / `MOUNTED` 且本应为 `OPEN`）、`V$INSTANCE.DATABASE_STATUS=INSTANCE RECOVERY` 长时间未恢复、主备 `NEED REPAIR` 且无可用备库等 |

### 2.2 "无记录"特别要求

**"无记录"不一定等于异常**，必须结合上下文解释：

| 视图 / 维度 | 无记录的合理场景 | 不应直接判异常的前提 |
|------------|---------------|-------------------|
| `V$ARCHIVED_LOG` | `V$DATABASE.LOG_MODE=NOARCHIVELOG`，未启用归档 | 需先确认是否启用归档 |
| `V$ARCHIVE_DEST_STATUS` / `GV$ARCHIVE_DEST_STATUS` | 当前节点为主库且未配置下游备库；或当前节点为没有下游级联备的普通备库 | 需先确认 `DATABASE_ROLE` 与环境 / 拓扑关系；不得仅凭该视图无记录判断是否存在主备环境 |
| `V$REPLICATION_STATUS` / `GV$REPLICATION_STATUS` | 当前节点为主库（主库侧没有备库侧记录） | 不能直接判数据库异常；需结合 `DATABASE_ROLE` 与环境 / 拓扑关系解释 |
| `DBA_BACKUP_SET` | 从未执行过备份 / 新建库 / 备份策略由外部工具（如 yasrman catalog）管理 | 需结合组织是否有备份 SLA |
| `V$DIAG_INCIDENT` | 自实例启动以来无严重错误 | 应结合 `V$DATABASE.STATUS` 与告警日志综合判断（本 Skill 不读取告警日志文件） |
| `DBA_OBJECTS` 中 `STATUS='INVALID'` | 数据库中无无效对象 | 直接判正常 |

**未配置备库时，`V$ARCHIVE_DEST_STATUS` 无记录不能直接判异常**；**未启用归档时，`V$ARCHIVED_LOG` 无记录不能直接判异常**；**`V$ARCHIVE_DEST_STATUS` 无记录不仅可能意味着"未配置备库"，还可能因为当前连接的是一个没有下游备库的普通备库**；**`V$REPLICATION_STATUS` 在主库侧没有备库侧记录，不能直接判数据库异常**。HA 相关视图无记录必须结合 `DATABASE_ROLE` + 环境 / 拓扑关系 + 当前查询所在节点角色解释。

---

## 三、V$ / GV$ / DV$ 作用域要求

严格依据 YashanDB 官方动态视图语义区分：

| 前缀 | 作用域（官方语义） | 适用说明 |
|------|------------------|---------|
| `V$` | 当前所在实例节点数据，**所有部署形态一致** | 单机部署 / 共享集群单节点查看 / 分布式节点本节点查看 |
| `GV$` | 详见下表（按部署形态不同语义有别） | 单机等同 V$；共享集群汇聚所有实例；分布式 CN 节点汇聚所有节点、其他节点等同 V$ |
| `DV$` | **仅分布式部署存在**，查询所有节点汇聚数据 | 仅分布式部署 |

**GV$ 在不同部署形态下的语义（严格按官方定义）**：

| 部署形态 | GV$ 语义 | 区分实例字段 |
|---------|---------|-------------|
| 单机部署 | `GV$` 等同 `V$` | 无需 `INST_ID` 区分 |
| 共享集群 | `GV$` 汇聚所有实例，用 `INST_ID` 区分实例 | `INST_ID` |
| 分布式部署（CN 节点） | `GV$` 汇聚所有节点数据 | `INST_ID` |
| 分布式部署（其他节点） | `GV$` 等同 `V$` | 仅本节点 |

**关键约束**：
- 单机不能假设需要 `DV$`
- 共享集群环境不能只看单节点 `V$` 就声称代表整个集群
- 分布式环境选择 `GV$` / `DV$` 时必须符合官方语义，**不得笼统写成"GV$ 在所有分布式节点都代表整个集群"**
- **`GV$` 不允许与 `DV$` 做关联查询**
- **分布式环境下 `GV$` 暂时不能与用户表关联**
- 不得把不同作用域数据直接相加后得出错误结论
- 如果某视图没有对应 `GV$` / `DV$` 版本，不得自行杜撰

---

## 三-1、不同部署模式下的实例标识规则（非"部署模式判断"）

> **重要修正**：以下为"不同部署模式下的实例标识规则"，**不是"部署模式判断"**。`INSTANCE_NUMBER = 1` 本身**不能证明数据库一定是单机部署**。部署模式应来自明确的环境 / 拓扑 / 平台连接信息；在已知部署模式后，再根据官方规则选择 `INSTANCE_NUMBER` 或 `GROUP_ID` / `GROUP_NODE_ID` 作为实例标识。**不得仅凭 `INSTANCE_NUMBER` 反推出产品部署形态**。

| 部署模式 | 实例标识规则（已知部署模式后适用） |
|---------|--------------------------------|
| 单机部署 | `INSTANCE_NUMBER = 1`（仅在已知单机部署后使用，不作为反推部署模式的依据） |
| 共享集群部署 | 取 `GV$INSTANCE.INSTANCE_NUMBER`，并以 `INST_ID` 区分不同实例 |
| 分布式集群部署 | 取 `GV$INSTANCE.INSTANCE_NUMBER` |
| 存算一体分布式集群部署 | 取 `GV$INSTANCE.GROUP_ID` 与 `GROUP_NODE_ID` 拼接，格式如 `'3-1'` |

> 部署模式判断依据来源：官方文档 - DBMS_AWR.AWR_REPORT 参数说明。本 Skill 在使用 `INSTANCE_NUMBER` 等字段前，应优先从环境信息获取部署模式，不假设、不反推。

---

## 四、巡检查询参考（只读）

### 4.1 数据库 / 实例状态

#### 4.1.1 数据库信息（V$DATABASE）

> **依据 YashanDB 官方文档**：`V$DATABASE` 显示当前实例的数据库汇总信息。
> - `DATABASE_ROLE`（非 `ROLE`）：值为 PRIMARY / STANDBY / LOGICAL STANDBY
> - `LOG_MODE`：ARCHIVELOG（已开启归档）/ NOARCHIVELOG（未开启归档）
> - `OPEN_MODE`：READ_ONLY / READ_WRITE / MOUNTED
> - `STATUS`：NORMAL / NEED REPAIR / REDO MISMATCH / ABNORMAL
> - `PROTECTION_MODE` / `PROTECTION_LEVEL`：MAXIMUM PERFORMANCE / MAXIMUM AVAILABILITY / MAXIMUM PROTECTION
> - `SWITCHOVER_STATUS`：NOT ALLOWED / TO STANDBY / TO PRIMARY / WAIT PRIMARY DEMOTE / PROMOTING / DEMOTING

```sql
-- 数据库信息（DATABASE_ROLE 非 ROLE；STATUS 为数据库状态，非实例状态）
SELECT DATABASE_ID,
       DATABASE_NAME,
       DATABASE_ROLE,
       LOG_MODE,
       OPEN_MODE,
       STATUS,
       PROTECTION_MODE,
       PROTECTION_LEVEL,
       SWITCHOVER_STATUS,
       CURRENT_SCN,
       FLASHBACK_ON,
       GUARD_STATUS
FROM   V$DATABASE;
```

> **状态判定（基于官方字段值，非硬编码阈值）**：
> - `STATUS = 'NORMAL'` → 正常
> - `STATUS = 'NEED REPAIR'` / `'REDO MISMATCH'` → 异常（备库状态异常或日志不匹配，需检查和修复）
> - `STATUS = 'ABNORMAL'` → 严重（数据库处于异常状态，不能执行写操作，需立即介入；`OPEN_MODE` 与 `STATUS` 是两个独立字段，分别按实际查询结果展示，**不自行推断 `OPEN_MODE` 一定等于 `READ_ONLY`**）
> - `LOG_MODE = 'NOARCHIVELOG'` → 不直接判异常，需结合是否配置主备、是否有备份策略
> - `OPEN_MODE = 'MOUNTED'` / `'READ_ONLY'` → 关注（需结合预期运行模式判断）

#### 4.1.2 实例信息（V$INSTANCE，本节点视图）

> **依据 YashanDB 官方文档**：`V$INSTANCE` 显示当前实例状态的汇总信息。
> - `STATUS`：CLOSED / STARTED / MOUNTED / OPEN / OPEN UPGRADE
> - `INSTANCE_ROLE`：MASTER_ROLE / NORMAL_ROLE（仅在共享集群/分布式集群部署下有意义，其它部署模式下恒为 MASTER_ROLE）
> - `DATABASE_STATUS`：ACTIVE / INSTANCE RECOVERY

```sql
-- 实例信息（依据官方 V$INSTANCE 字段，本节点视图）
SELECT STATUS,
       VERSION,
       STARTUP_TIME,
       HOST_NAME,
       INSTANCE_NUMBER,
       INSTANCE_NAME,
       INSTANCE_ROLE,
       DATABASE_STATUS,
       PARALLEL
FROM   V$INSTANCE;
```

> **状态判定**：
> - `STATUS = 'OPEN'` 且 `DATABASE_STATUS = 'ACTIVE'` → 正常
> - `STATUS = 'OPEN UPGRADE'` → 关注（升级模式）
> - `STATUS = 'MOUNTED'` / `'STARTED'` → 关注或异常（需结合预期运行模式）
> - `STATUS = 'CLOSED'` → 严重（数据库进程正在启动，无法操作）
> - `DATABASE_STATUS = 'INSTANCE RECOVERY'` → 关注或异常（共享集群下有实例退出或加入，需结合持续时间判断）

#### 4.1.3 集群范围实例信息（GV$INSTANCE）

> **依据 YashanDB 官方文档**：`GV$INSTANCE` 为集群范围视图。
> - 仅当已知部署模式为共享集群 / 分布式部署时使用；单机部署下 `GV$` 等同 `V$`，无需重复查询

```sql
-- 集群范围实例信息（GV$INSTANCE，依据官方字段）
-- 仅当已知部署模式为共享集群 / 分布式部署时使用；单机部署下 GV$ 等同 V$，无需重复查询
SELECT INST_ID,
       GROUP_ID,
       GROUP_NODE_ID,
       STATUS,
       VERSION,
       STARTUP_TIME,
       HOST_NAME,
       INSTANCE_NUMBER,
       INSTANCE_NAME,
       INSTANCE_ROLE,
       DATABASE_STATUS
FROM   GV$INSTANCE
ORDER BY INST_ID;
```

> **GV$ 结果解释（严格按官方语义）**：
> - 单机部署：`GV$` 等同 `V$`，结果只含本实例一行
> - 共享集群：`GV$` 汇聚所有实例，`INST_ID` 区分实例，每行对应一个实例
> - 分布式部署（CN 节点）：`GV$` 汇聚所有节点数据
> - 分布式部署（其他节点）：`GV$` 等同 `V$`，只含本节点
> - **不得将不同 `INST_ID` 的状态字段直接相加后称为"集群总状态"**，应按节点分别展示
> - **分布式环境下 `GV$` 不能与用户表关联**

> **实例标识规则**（见第三章-1）：在已知部署模式后，按部署模式选择 `INSTANCE_NUMBER` 或 `GROUP_ID` / `GROUP_NODE_ID` 作为实例标识。**不得仅凭 `INSTANCE_NUMBER = 1` 反推为单机部署**。

### 4.2 数据文件与空间（V$DATAFILE）

> **依据 YashanDB 官方文档**：`V$DATAFILE` 字段为 `ID` / `NAME` / `CREATION_TIME` / `TS#` / `BLOCKS` / `BLOCK_SIZE` / `BYTES` / `STATUS` / `RELATIVE_FNO` / `AUTO_EXTEND` / `NEXT_SIZE` / `MAX_SIZE` / `FREE_BLOCKS` / `DISK_BYTES` / `SHADOW`。
> - `STATUS`：online / offline / recover
>   - `online`：正常在线
>   - `offline`：不可用
>   - `recover`：不可用，需要恢复
> - `BYTES` / `NEXT_SIZE` / `MAX_SIZE` / `DISK_BYTES`：单位**字节**
> - `BLOCK_SIZE`：单位**字节**
> - `BLOCKS` / `FREE_BLOCKS`：单位**块数**
> - `AUTO_EXTEND`：是否自动扩展
> - **该视图本身不直接返回"使用率 %"字段**，如需展示使用率需基于 `BYTES` / `FREE_BLOCKS` / `BLOCK_SIZE` 计算，并明确标注为计算值
> - **小版本差异说明**：如早期 23.4 小版本文档定义不同，应按目标服务端版本处理；但实际查询一旦返回 `recover`，**不得将其视为非法值或不存在的状态**

```sql
-- 数据文件与空间查询（官方字段，不杜撰字段）
SELECT ID,
       NAME,
       TS#,
       BLOCKS,
       BLOCK_SIZE,
       BYTES,
       STATUS,
       RELATIVE_FNO,
       AUTO_EXTEND,
       NEXT_SIZE,
       MAX_SIZE,
       FREE_BLOCKS,
       DISK_BYTES,
       CREATION_TIME
FROM   V$DATAFILE
ORDER BY TS#, ID;
```

```sql
-- 数据文件空间使用情况（基于官方字段计算，明确标注为计算值）
-- FREE_BLOCKS * BLOCK_SIZE 为空闲字节；BYTES 为文件当前大小；MAX_SIZE 为最大可扩至大小
SELECT ID,
       NAME,
       TS#,
       STATUS,
       BYTES,
       BLOCK_SIZE,
       FREE_BLOCKS,
       FREE_BLOCKS * BLOCK_SIZE AS FREE_BYTES,
       CASE
         WHEN BYTES > 0 THEN ROUND((1 - (FREE_BLOCKS * BLOCK_SIZE * 1.0) / BYTES) * 100, 2)
         ELSE NULL
       END AS USED_PCT,
       AUTO_EXTEND,
       NEXT_SIZE,
       MAX_SIZE
FROM   V$DATAFILE
ORDER BY TS#, ID;
```

> **空间风险判定（基于实际状态与字段组合，不硬编码固定阈值）**：
> - `STATUS = 'offline'` → 异常（数据文件不可用，需结合业务影响判断严重程度）
> - `STATUS = 'recover'` → 异常（数据文件不可用，需要恢复；本 Skill 只报告，不执行 `RECOVER`，由具备权限的运维处理）
> - `AUTO_EXTEND = 'OFF'` 且 `FREE_BYTES` 较少 → 关注（需结合组织空间阈值判断）
> - `AUTO_EXTEND = 'ON'` 且 `MAX_SIZE` 仍远大于 `BYTES` → 可缓解空间风险，但需结合磁盘可用空间（本 Skill 不执行 `df`，需提示由具备 OS 权限的运维确认）
> - **不得硬编码"使用率 ≥ 90% = 严重"等 YashanDB 官方不存在的固定阈值**；若组织有空间阈值规范，应基于组织阈值判定并明确标注依据来源

### 4.3 无效对象（DBA_OBJECTS）

> **依据 YashanDB 官方文档**：`DBA_OBJECTS` 字段为 `OWNER` / `OBJECT_NAME` / `SUBOBJECT_NAME` / `OBJECT_ID` / `DATA_OBJECT_ID` / `OBJECT_TYPE`（**VARCHAR(18)，取值采用数字编码表示对象类型**，例如 1=TABLE、2=VIEW、14=PACKAGE、19=PACKAGE BODY 等）/ `CREATED` / `LAST_DDL_TIME` / `STATUS`（VALID/INVALID）/ `TEMPORARY` / `GENERATED` / `DATABASE_MAINTAINED`（Y/N）等。
> - **`OBJECT_TYPE` 字段类型为 `VARCHAR(18)`，但其取值采用数字编码表示对象类型**，**不得使用 `OBJECT_TYPE='TABLE'` 等字符串对象名称判断**
> - 如需按类型过滤，应依据官方数字编码值处理（如 `OBJECT_TYPE = '1'` 表示 TABLE），**不得杜撰映射关系**
> - `DATABASE_MAINTAINED`：Y=数据库系统创建 / N=用户创建

```sql
-- 无效对象统计（按 OWNER / OBJECT_TYPE 分组，OBJECT_TYPE 为 VARCHAR(18)，取值为数字编码）
SELECT OWNER,
       OBJECT_TYPE,
       COUNT(*) AS INVALID_COUNT
FROM   DBA_OBJECTS
WHERE  STATUS = 'INVALID'
GROUP BY OWNER, OBJECT_TYPE
ORDER BY INVALID_COUNT DESC, OWNER, OBJECT_TYPE;
```

```sql
-- 无效对象明细（区分用户对象与系统对象，TOP N）
SELECT OWNER,
       OBJECT_NAME,
       OBJECT_TYPE,
       OBJECT_ID,
       DATABASE_MAINTAINED,
       CREATED,
       LAST_DDL_TIME
FROM   DBA_OBJECTS
WHERE  STATUS = 'INVALID'
ORDER BY
  CASE DATABASE_MAINTAINED WHEN 'N' THEN 0 ELSE 1 END,
  OWNER,
  OBJECT_TYPE,
  OBJECT_NAME
FETCH FIRST :top_n ROWS ONLY;
```

> **巡检原则**：
> - **只报告，不自动 COMPILE / DROP**（不执行 `ALTER ... COMPILE`、不 `DROP` 任何对象）
> - 区分用户对象（`DATABASE_MAINTAINED='N'`）与系统对象（`DATABASE_MAINTAINED='Y'`）：用户对象 `INVALID` 应报告关注，系统对象 `INVALID` 应报告关注或异常（需结合是否影响核心功能）
> - `OBJECT_TYPE` 为 `VARCHAR(18)`，取值采用数字编码表示对象类型；结果展示时可在注释中映射为可读名称（如 1=TABLE），但 SQL 中不得使用 `OBJECT_TYPE='TABLE'` 等字符串对象名称判断

### 4.4 诊断事件（V$DIAG_INCIDENT）

> **依据 YashanDB 官方文档**：`V$DIAG_INCIDENT` 字段为 `INCIDENT_ID` / `PROBLEM_ID` / `SESSION_ID` / `CREATE_TIME` / `FLOOD_CONTROL_NUMBER` / `ERROR_NUMBER` / `ERROR_ARGUMENT` / `ERROR_COMMENTS` / `ERROR_MESSAGE`。
> - 该视图显示当前所有事件信息（**仅当前实例节点**；分布式全节点汇聚请使用 `DV$DIAG_INCIDENT`，本 Skill 默认不主动使用 `DV$`）
> - YashanDB 通过 `V$DIAG_INCIDENT` 查看数据库运行过程中出现的严重错误，获取诊断数据

```sql
-- 诊断事件查询（按 CREATE_TIME 倒序，TOP N）
SELECT INCIDENT_ID,
       PROBLEM_ID,
       SESSION_ID,
       CREATE_TIME,
       FLOOD_CONTROL_NUMBER,
       ERROR_NUMBER,
       ERROR_ARGUMENT,
       ERROR_COMMENTS,
       ERROR_MESSAGE
FROM   V$DIAG_INCIDENT
ORDER BY CREATE_TIME DESC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 诊断事件按 ERROR_NUMBER 汇总（便于识别重复事件）
SELECT ERROR_NUMBER,
       COUNT(*) AS INCIDENT_COUNT,
       MIN(CREATE_TIME) AS FIRST_TIME,
       MAX(CREATE_TIME) AS LAST_TIME,
       MAX(ERROR_COMMENTS) AS SAMPLE_COMMENTS
FROM   V$DIAG_INCIDENT
GROUP BY ERROR_NUMBER
ORDER BY INCIDENT_COUNT DESC;
```

> **巡检原则**：
> - **只报告已有事件，不执行 DUMP 或修复**（不执行 `ALTER SYSTEM DUMP`、不调用 `DBMS_HM` 相关修复过程）
> - 事件应与 `V$DATABASE.STATUS` 关联：若 `V$DATABASE.STATUS = 'ABNORMAL'`，应结合事件 `ERROR_COMMENTS` / `ERROR_MESSAGE` 解释异常原因
> - **`V$DIAG_INCIDENT` 无记录不一定等于无故障**：自实例启动以来无严重错误时无记录属正常；应结合 `V$DATABASE.STATUS` 综合判断
> - 本 Skill 不读取告警日志文件（不执行 `cat` 等 OS 命令），如需告警日志内容由具备 OS 权限的运维获取

### 4.5 归档状态（V$ARCHIVED_LOG / GV$ARCHIVED_LOG）

> **依据 YashanDB 官方文档**：`V$ARCHIVED_LOG` 字段为 `NAME` / `SEQUENCE#` / `THREAD#` / `RESETLOGS_ID` / `FIRST_CHANGE#` / `FIRST_TIME` / `NEXT_CHANGE#` / `NEXT_TIME` / `BLOCKS` / `BLOCK_SIZE` / `COMPLETION_TIME` / `COMPRESSED` / `FAL` / `REGISTRAR`（MANUAL/ARCH）/ `STATUS`（A=Available）/ `ARCHIVED`（YES/NO）/ `DELETED`（YES/NO）。
> - **`BACKUP_COUNT` 自 23.4.2 起新增到 `V$ARCHIVED_LOG` / `GV$ARCHIVED_LOG`**：版本 ≥ 23.4.2 可查询 `BACKUP_COUNT`；版本 < 23.4.2 不得假设该字段存在，归档查询应回退为不包含 `BACKUP_COUNT` 的字段集合，**不要让 23.4.1 环境因为 `BACKUP_COUNT` 导致整项巡检失败**
> - `BACKUP_COUNT` 只表示归档日志已备份次数，**不能单独代表整体数据库备份策略健康**
> - 只查询必要的最近记录，避免全表扫描
> - **`V$DATABASE.LOG_MODE=NOARCHIVELOG` 时归档视图无记录属正常，不判异常**

```sql
-- 最近 N 条归档记录（按 COMPLETION_TIME 倒序，版本 >= 23.4.2 含 BACKUP_COUNT）
SELECT NAME,
       SEQUENCE#,
       THREAD#,
       FIRST_CHANGE#,
       FIRST_TIME,
       NEXT_CHANGE#,
       NEXT_TIME,
       BLOCKS,
       BLOCK_SIZE,
       COMPLETION_TIME,
       STATUS,
       ARCHIVED,
       DELETED,
       BACKUP_COUNT,
       REGISTRAR,
       COMPRESSED
FROM   V$ARCHIVED_LOG
ORDER BY COMPLETION_TIME DESC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 回退查询：版本 < 23.4.2 时不含 BACKUP_COUNT（避免字段不存在导致整项巡检失败）
SELECT NAME,
       SEQUENCE#,
       THREAD#,
       FIRST_CHANGE#,
       FIRST_TIME,
       NEXT_CHANGE#,
       NEXT_TIME,
       BLOCKS,
       BLOCK_SIZE,
       COMPLETION_TIME,
       STATUS,
       ARCHIVED,
       DELETED,
       REGISTRAR,
       COMPRESSED
FROM   V$ARCHIVED_LOG
ORDER BY COMPLETION_TIME DESC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 归档记录按 THREAD# 汇总（共享集群 / 分布式环境适用，仅当存在多个 THREAD# 时有意义）
-- 使用 SUM(CASE WHEN ...) 替代未经确认的 aggregate FILTER 子句
SELECT THREAD#,
       COUNT(*) AS TOTAL_COUNT,
       SUM(CASE WHEN STATUS = 'A' THEN 1 ELSE 0 END) AS AVAILABLE_COUNT,
       SUM(CASE WHEN DELETED = 'YES' THEN 1 ELSE 0 END) AS DELETED_COUNT,
       MAX(SEQUENCE#) AS MAX_SEQUENCE,
       MAX(COMPLETION_TIME) AS LAST_COMPLETION_TIME
FROM   V$ARCHIVED_LOG
GROUP BY THREAD#
ORDER BY THREAD#;
```

```sql
-- 集群范围归档记录（GV$ARCHIVED_LOG，仅共享集群 / 分布式 CN 节点使用；单机部署下等同 V$）
-- 仅当已知部署模式为共享集群 / 分布式部署时使用
SELECT INST_ID,
       THREAD#,
       SEQUENCE#,
       COMPLETION_TIME,
       STATUS,
       ARCHIVED,
       DELETED
FROM   GV$ARCHIVED_LOG
ORDER BY COMPLETION_TIME DESC
FETCH FIRST :top_n ROWS ONLY;
```

> **巡检原则**：
> - **不执行归档、清理或备份命令**（不执行 `ALTER SYSTEM SWITCH LOGFILE` / `ALTER SYSTEM ARCHIVE LOG` / 归档清理 / `BACKUP`）
> - **`V$ARCHIVED_LOG` 无记录**：若 `V$DATABASE.LOG_MODE = 'NOARCHIVELOG'`，属正常；若 `LOG_MODE = 'ARCHIVELOG'` 但无记录，应关注（可能从未发生日志切换或归档进程异常，需结合 `V$INSTANCE` 状态综合判断）
> - **不得把不同 `THREAD#` / `INST_ID` 的归档序列号直接相加**，应按节点 / 线程分别展示

### 4.6 主备 / HA（按节点角色选择视图：主库侧 V$ARCHIVE_DEST_STATUS / 备库侧 V$REPLICATION_STATUS）

> **巡检流程（依据 YashanDB 官方"高可用日常监控"）**：
> 1. 先通过 `V$DATABASE.DATABASE_ROLE` 与环境 / 拓扑信息确认当前节点角色（PRIMARY / STANDBY / LOGICAL STANDBY）
> 2. 当前节点为主库（`DATABASE_ROLE=PRIMARY`），且配置下游备库：使用 `V$ARCHIVE_DEST_STATUS` / `GV$ARCHIVE_DEST_STATUS` 检查下游备库状态
> 3. 当前节点为备库（`DATABASE_ROLE=STANDBY` / `LOGICAL STANDBY`）：使用 `V$REPLICATION_STATUS` / `GV$REPLICATION_STATUS` 检查与上游主库的 redo 传输 / 回放状态
> 4. 若该备库同时是级联备的上级节点，可再使用 `V$ARCHIVE_DEST_STATUS` 检查其下游级联备

#### 4.6.1 主库侧 - 下游备库状态（V$ARCHIVE_DEST_STATUS / GV$ARCHIVE_DEST_STATUS）

> **依据 YashanDB 官方文档**：`V$ARCHIVE_DEST_STATUS` 属于主库侧查看备库列表和状态的视图。字段为 `DEST_ID` / `DEST_NAME` / `CONNECTION`（CONNECTED/DISCONNECTED）/ `PEER_ADDR` / `STATUS`（NORMAL/PENDING/NEED REPAIR/UNKNOWN）/ `DATABASE_MODE`（STARTED/MOUNTED/OPEN/UNKNOWN）/ `RECEIVED_SEQ#` / `RECEIVED_LFN` / `APPLIED_SEQ#` / `APPLIED_LFN` / `SYNCHRONIZATION_STATUS`（预留字段）/ `SYNCHRONIZED`（YES/NO）/ `GAP_STATUS`（NO GAP/HAS GAP）/ `DISCONNECT_TIME` / `DEPOSIT_THREAD#` / `RECEIVED_SCN` / `DB_UNIQUE_NAME`。
> - **`SYNCHRONIZATION_STATUS` 为预留字段，不得作为判定依据**
> - 级联备场景中，上级备库如果存在下游级联备，也可以通过该视图查看其下游备库
> - **`V$ARCHIVE_DEST_STATUS` 无记录不仅可能"未配置备库"，还可能因为当前连接的是一个没有下游备库的普通备库**，不得仅凭该视图无记录判断是否存在主备环境

```sql
-- 主库侧 - 下游备库状态查询（仅当 DATABASE_ROLE=PRIMARY 且配置下游备库时执行）
SELECT DEST_ID,
       DEST_NAME,
       CONNECTION,
       PEER_ADDR,
       STATUS,
       DATABASE_MODE,
       RECEIVED_SEQ#,
       APPLIED_SEQ#,
       SYNCHRONIZED,
       GAP_STATUS,
       DB_UNIQUE_NAME,
       DISCONNECT_TIME
FROM   V$ARCHIVE_DEST_STATUS
ORDER BY DEST_ID;
```

```sql
-- 集群范围下游备库状态（GV$ARCHIVE_DEST_STATUS，仅共享集群 / 分布式 CN 节点使用）
-- 仅当已知部署模式为共享集群 / 分布式部署时使用
SELECT INST_ID,
       DEST_ID,
       DEST_NAME,
       CONNECTION,
       STATUS,
       SYNCHRONIZED,
       GAP_STATUS,
       DB_UNIQUE_NAME
FROM   GV$ARCHIVE_DEST_STATUS
ORDER BY INST_ID, DEST_ID;
```

> **主库侧 HA 状态判定（基于官方字段值）**：
>
> | 字段 | 值 | 判定 |
> |------|---|------|
> | `CONNECTION` | `CONNECTED` | 正常 |
> | `CONNECTION` | `DISCONNECTED` | 异常（备库连接断开，需结合 `DISCONNECT_TIME` 判断持续时间） |
> | `STATUS` | `NORMAL` | 正常 |
> | `STATUS` | `PENDING` | 关注（主备日志同步未就绪） |
> | `STATUS` | `NEED REPAIR` | 异常（需要修复备库） |
> | `STATUS` | `UNKNOWN` | 关注（未连接，状态未知，通常配合 `CONNECTION=DISCONNECTED`） |
> | `SYNCHRONIZED` | `YES` | 正常 |
> | `SYNCHRONIZED` | `NO` | 关注（备库日志未与主库完成同步） |
> | `GAP_STATUS` | `NO GAP` | 正常 |
> | `GAP_STATUS` | `HAS GAP` | 异常（备库存在 redo gap，redo 文件不连续） |
>
> - **`V$ARCHIVE_DEST_STATUS` 无记录不能直接判异常**：需先确认 `DATABASE_ROLE` 与环境 / 拓扑关系；无记录可能因为未配置备库，也可能因为当前节点是没有下游备库的普通备库
> - 多个备库时按 `DEST_ID` 分别展示，不混合判定
> - **`SYNCHRONIZATION_STATUS` 为预留字段，不作为判定依据**

#### 4.6.2 备库侧 - 与上游主库同步状态（V$REPLICATION_STATUS / GV$REPLICATION_STATUS）

> **依据 YashanDB 官方文档**：`V$REPLICATION_STATUS` 属于备库侧查看自身与主库之间 redo 传输 / 回放状态的视图。字段为 `THREAD#` / `CONNECTION`（CONNECTED/DISCONNECTED）/ `STATUS`（NORMAL/NEED REPAIR）/ `PEER_ROLE` / `PEER_MODE` / `PEER_ADDR` / `PEER_POINT` / `PEER_LFN` / `RECEIVED_POINT` / `RECEIVED_LFN` / `APPLIED_POINT` / `APPLIED_LFN` / `TRANSPORT_LAG`（日志传输延迟，单位毫秒）/ `APPLY_LAG`（日志回放延迟，单位毫秒）/ `APPLY_FINISH_TIME`（日志回放预计剩余时间，单位毫秒）/ `GAP_SEQ#`（redo GAP 最小日志序列号，0 表示不存在 redo GAP）/ `ERROR` / `TIME_SINCE_LAST_MSG`（距离最近收到主库消息经过时间，单位秒）。
> - **`V$REPLICATION_STATUS` 在主库侧没有备库侧记录，不能直接判数据库异常**
> - `TRANSPORT_LAG` / `APPLY_LAG` 只报告实际值及相对情况，**没有组织 SLA 或明确基线时不得硬编码"超过 X ms 就是异常"**
> - 若该备库同时是级联备的上级节点，可再使用 `V$ARCHIVE_DEST_STATUS` 检查其下游级联备

```sql
-- 备库侧 - 与上游主库同步状态查询（仅当 DATABASE_ROLE=STANDBY / LOGICAL STANDBY 时执行）
SELECT THREAD#,
       CONNECTION,
       STATUS,
       PEER_ROLE,
       PEER_MODE,
       PEER_ADDR,
       PEER_POINT,
       PEER_LFN,
       RECEIVED_POINT,
       RECEIVED_LFN,
       APPLIED_POINT,
       APPLIED_LFN,
       TRANSPORT_LAG,
       APPLY_LAG,
       APPLY_FINISH_TIME,
       GAP_SEQ#,
       ERROR,
       TIME_SINCE_LAST_MSG
FROM   V$REPLICATION_STATUS
ORDER BY THREAD#;
```

```sql
-- 集群范围备库同步状态（GV$REPLICATION_STATUS，仅共享集群 / 分布式 CN 节点使用）
-- 仅当已知部署模式为共享集群 / 分布式部署时使用
SELECT INST_ID,
       THREAD#,
       CONNECTION,
       STATUS,
       PEER_ADDR,
       TRANSPORT_LAG,
       APPLY_LAG,
       GAP_SEQ#,
       TIME_SINCE_LAST_MSG
FROM   GV$REPLICATION_STATUS
ORDER BY INST_ID, THREAD#;
```

> **备库侧 HA 状态判定（基于官方字段值）**：
>
> | 字段 | 值 | 判定 |
> |------|---|------|
> | `CONNECTION` | `CONNECTED` | 正常 |
> | `CONNECTION` | `DISCONNECTED` | 异常（与主库连接断开，需结合 `TIME_SINCE_LAST_MSG` 判断持续时间） |
> | `STATUS` | `NORMAL` | 正常 |
> | `STATUS` | `NEED REPAIR` | 异常（需要修复备库） |
> | `GAP_SEQ#` | `0` | 正常（不存在 redo GAP） |
> | `GAP_SEQ#` | 非 `0` | 异常（存在 redo GAP，redo 文件不连续） |
> | `TRANSPORT_LAG` / `APPLY_LAG` | 任意值 | 只报告实际值及相对情况；**没有组织 SLA 或明确基线时不得硬编码"超过 X ms 就是异常"** |
> | `ERROR` | 非 NULL | 关注或异常（需结合 `ERROR` 内容判断） |
>
> - **`V$REPLICATION_STATUS` 在主库侧没有备库侧记录，不能直接判数据库异常**：需先确认 `DATABASE_ROLE` 与环境 / 拓扑关系
> - `TRANSPORT_LAG` / `APPLY_LAG` / `APPLY_FINISH_TIME` 单位为毫秒，`TIME_SINCE_LAST_MSG` 单位为秒，展示时需明确标注单位
> - **备库侧巡检只做只读诊断**：禁止 `BUILD DATABASE` / `repair` / `switchover` / `failover` / 参数修改 / 会话终止 / 任何修复操作

#### 4.6.3 HA 巡检安全边界

> - **不执行 `BUILD DATABASE` / `repair` / `switchover` / `failover`**（不执行 `ALTER DATABASE ... TO STANDBY/PRIMARY`、不执行备库重建）
> - **不修改参数**（不执行 `ALTER SYSTEM SET` / `ALTER SESSION SET`）
> - **不终止会话**（不执行 `ALTER SYSTEM KILL SESSION` / `DISCONNECT SESSION`）
> - **不执行任何修复操作**（只读诊断，发现问题只报告，由具备权限的运维处理）
> - **`TRANSPORT_LAG` / `APPLY_LAG` 不硬编码不存在的固定阈值**：只报告实际值及相对情况，若组织有 SLA 基线，应基于组织 SLA 判定并明确标注依据来源

### 4.7 备份历史（DBA_BACKUP_SET 为主，可选补充 DBA_ARCHIVE_BACKUPSET / DBA_DATAFILE_BACKUPSET）

> **职责划分（依据 YashanDB 官方文档）**：
> - `DBA_BACKUP_SET`：作为全库 **FULL / INCREMENTAL** 备份历史的主要检查来源。**`DBA_BACKUP_SET.TYPE` 仅 `FULL` / `INCREMENTAL`**（**不包含 `ARCHIVE` / `TABLESPACE`**，归档日志备份与表空间 / 数据文件备份由其它视图管理）。
> - `DBA_ARCHIVE_BACKUPSET`：归档日志备份集视图，`TYPE` 取值 `FULL` / `INCREMENTAL` / `ARCHIVE`。如确有归档备份历史巡检需求，可作为可选只读补充，字段必须依据官方文档确认（含 `RECID#` / `INSTANCE_NUMBER#` / `START_TIME` / `COMPLETION_TIME` / `TYPE` / `PATH` / `TAG` / `COMPRESS_ALGO` / `COMPRESS_LEVEL` / `ENCRYPT_ALGO` / `INPUT_BYTES` / `OUTPUT_BYTES` / `SEQUENCE_BEGIN#` / `SEQUENCE_END#` / `MIN_FIRST_CHANGE#` / `MAX_NEXT_CHANGE#` / `RESTORE_TIME`）。
> - `DBA_DATAFILE_BACKUPSET`：表空间 / 数据文件备份集视图，`TYPE` 取值 `FULL` / `INCREMENTAL`。如确有表空间 / 数据文件备份巡检需求，可作为可选只读补充，字段必须依据官方文档确认（含 `RECID#` / `START_TIME` / `COMPLETION_TIME` / `TYPE` / `INCREMENT_LEVEL` / `INCREMENT_ID#` / `PATH` / `TAG` / `IDENT` / `TRUNC_LSN` / `FILE#` / `TS#` / `TSNAME` / `COMPRESS_ALGO` / `COMPRESS_LEVEL` / `ENCRYPT_ALGO` / `INPUT_BYTES` / `OUTPUT_BYTES` / `RCY_BEGIN_ASN` / `RCY_BEGIN_LFN` / `RCY_END_ASN` / `RCY_END_LFN` / `BS_KEY` / `IS_BUCKET` / `RESTORE_TIME` / `CHECKPOINT_TIME` / `CHECKPOINT_SCN`）。

> **依据 YashanDB 官方文档**：`DBA_BACKUP_SET`（23.4）字段为 `RECID#` / `START_TIME` / `COMPLETION_TIME` / `TYPE`（**仅 FULL / INCREMENTAL**）/ `INCREMENT_LEVEL`（0/1）/ `INCREMENT_ID#` / `PATH` / `TAG` / `TRUNC_LSN` / `COMPRESS_LEVEL` / `INPUT_BYTES` / `OUTPUT_BYTES` / `RCY_BEGIN_ASN` / `RCY_BEGIN_LFN` / `RCY_END_ASN` / `RCY_END_LFN` / `COMPRESS_ALGO` / `ENCRYPT_ALGO` / `DEFAULT_BASE` / `RESTORE_TIME` / `CHECKPOINT_TIME` / `CHECKPOINT_SCN` / `SPC_IMPORT_SCN` / `SPC_IMPORT_LSN` / `BS_KEY`。
> - **23.4 版本 `DBA_BACKUP_SET` 无 `BS_STATUS` / `CON_ID` / `CON_UID` 字段**（这些字段在 23.5 起引入），**不得在 23.4 假设存在**
> - `START_TIME` / `COMPLETION_TIME` 根据内部 SCN 转换得来，可能与实际机器时间存在误差

```sql
-- 最近 N 个全库备份集（DBA_BACKUP_SET，TYPE 仅 FULL / INCREMENTAL，按 COMPLETION_TIME 倒序）
SELECT RECID#,
       START_TIME,
       COMPLETION_TIME,
       TYPE,
       INCREMENT_LEVEL,
       INCREMENT_ID#,
       PATH,
       TAG,
       BS_KEY,
       INPUT_BYTES,
       OUTPUT_BYTES,
       COMPRESS_ALGO,
       ENCRYPT_ALGO,
       CHECKPOINT_TIME,
       CHECKPOINT_SCN
FROM   DBA_BACKUP_SET
ORDER BY COMPLETION_TIME DESC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 全库备份类型汇总（仅 FULL / INCREMENTAL，DBA_BACKUP_SET 不存在 ARCHIVE / TABLESPACE 类型）
SELECT TYPE,
       COUNT(*) AS SET_COUNT,
       MAX(COMPLETION_TIME) AS LAST_COMPLETION_TIME,
       SUM(INPUT_BYTES) AS TOTAL_INPUT_BYTES,
       SUM(OUTPUT_BYTES) AS TOTAL_OUTPUT_BYTES
FROM   DBA_BACKUP_SET
GROUP BY TYPE
ORDER BY SET_COUNT DESC;
```

```sql
-- 最近一次全量备份（DBA_BACKUP_SET，TYPE=FULL）
SELECT RECID#,
       START_TIME,
       COMPLETION_TIME,
       TYPE,
       INCREMENT_LEVEL,
       PATH,
       TAG,
       BS_KEY,
       CHECKPOINT_TIME,
       CHECKPOINT_SCN
FROM   DBA_BACKUP_SET
WHERE  TYPE = 'FULL'
ORDER BY COMPLETION_TIME DESC
FETCH FIRST 1 ROWS ONLY;
```

```sql
-- 可选补充：归档日志备份历史（DBA_ARCHIVE_BACKUPSET，仅在确有归档备份巡检需求时使用）
-- TYPE 取值 FULL / INCREMENTAL / ARCHIVE；字段以官方文档为准
SELECT RECID#,
       INSTANCE_NUMBER#,
       START_TIME,
       COMPLETION_TIME,
       TYPE,
       PATH,
       TAG,
       COMPRESS_ALGO,
       ENCRYPT_ALGO,
       INPUT_BYTES,
       OUTPUT_BYTES,
       SEQUENCE_BEGIN#,
       SEQUENCE_END#,
       MIN_FIRST_CHANGE#,
       MAX_NEXT_CHANGE#
FROM   DBA_ARCHIVE_BACKUPSET
ORDER BY COMPLETION_TIME DESC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 可选补充：表空间 / 数据文件备份历史（DBA_DATAFILE_BACKUPSET，仅在确有表空间备份巡检需求时使用）
-- TYPE 取值 FULL / INCREMENTAL；字段以官方文档为准
SELECT RECID#,
       START_TIME,
       COMPLETION_TIME,
       TYPE,
       INCREMENT_LEVEL,
       INCREMENT_ID#,
       PATH,
       TAG,
       FILE#,
       TS#,
       TSNAME,
       BS_KEY,
       CHECKPOINT_TIME,
       CHECKPOINT_SCN
FROM   DBA_DATAFILE_BACKUPSET
ORDER BY COMPLETION_TIME DESC
FETCH FIRST :top_n ROWS ONLY;
```

> **巡检原则**：
> - **不执行 `BACKUP` / `RESTORE` / `RECOVER`**（不执行 `BACKUP DATABASE` / `RESTORE DATABASE` / `RECOVER DATABASE`，不调用 yasrman 执行备份恢复）
> - 关注最近备份时间、类型、全量/增量等
> - **`DBA_BACKUP_SET.TYPE` 仅 `FULL` / `INCREMENTAL`**，**不得将 `ARCHIVE` / `TABLESPACE` 错误写成 `DBA_BACKUP_SET.TYPE` 的取值**
> - 归档日志备份历史由 `DBA_ARCHIVE_BACKUPSET` 管理；表空间 / 数据文件备份历史由 `DBA_DATAFILE_BACKUPSET` 管理；**职责不混淆**
> - **如果没有用户或公司备份 SLA，不硬编码"超过几天就是严重异常"**；若有组织 SLA，应基于 SLA 判定并明确标注依据来源
> - `DBA_BACKUP_SET` 无记录：可能从未执行过备份 / 新建库 / 备份策略由外部工具（如 yasrman catalog）管理，**应结合组织是否有备份 SLA 与备份管理方式综合判断**

### 4.8 当前会话（V$SESSION）

> **依据 YashanDB 官方文档**：`V$SESSION` 显示当前所有会话信息。字段含 `SID` / `SERIAL#` / `USERNAME` / `STATUS`（ACTIVE/INACTIVE/KILLED）/ `SQL_ID` / `PREV_SQL_ID` / `WAIT_EVENT` / `WAIT_CLASS` / `EXEC_START_TIME` / `LAST_CALL_ET` / `PROGRAM` / `OSUSER` / `MACHINE` / `IP_ADDRESS` / `TYPE`（USER/BACKGROUND）/ `LOGON_TIME` 等。

> **`LAST_CALL_ET` 语义重要说明（沿用已完成 Skill 的正确语义，避免误用）**：
> - 在 YashanDB 23.4.14+ 中，`V$SESSION.LAST_CALL_ET` 表示"会话最近一次调用的执行时间"（单位：秒）：
>   - 若会话 `STATUS = 'ACTIVE'`，该值表示会话变为活跃状态以来经过的时间
>   - 若会话 `STATUS = 'INACTIVE'`，该值表示会话变为非活跃状态以来经过的时间
> - **它不能无条件等同于"当前 SQL 已执行多久"**：会话进入活跃状态后可能执行多条 SQL，或等待资源、或处于网络交互，`LAST_CALL_ET` 反映的是"会话活跃持续时间"，不等于"当前 SQL 精确执行时长"
> - 因此**不得输出**"`LAST_CALL_ET=120s`，所以当前 SQL 已运行 120 秒"这种确定性结论
> - **判断当前 SQL 长时间执行，优先展示 `EXEC_START_TIME`**（当前 SQL 开始执行时间，TIMESTAMP 类型），再结合当前时间和 `LAST_CALL_ET` 做辅助判断
> - `LAST_CALL_ET` 仅作为会话活跃持续时间辅助指标，不冒充 SQL 精确执行时长

> **版本兼容说明**：
> - `V$SESSION.LAST_CALL_ET` 依据 YashanDB 官方 Release Notes，自 **23.4.14** 小版本起在 `V$SESSION` 中提供；更早的小版本可能不存在该字段
> - 若当前实例版本低于 23.4.14 或字段不存在，应**保守回退**为基于 `EXEC_START_TIME` 进行辅助判断，**不使用未经确认的时间计算语法**

#### 4.8.1 会话状态统计（轻量健康检查）

```sql
-- 会话状态统计（USER vs BACKGROUND × ACTIVE/INACTIVE/KILLED）
SELECT TYPE,
       STATUS,
       COUNT(*) AS SESSION_COUNT
FROM   V$SESSION
GROUP BY TYPE, STATUS
ORDER BY TYPE, STATUS;
```

```sql
-- 按用户统计会话数（仅 USER 会话，使用 SUM(CASE WHEN ...) 替代未经确认的 aggregate FILTER 子句）
SELECT USERNAME,
       COUNT(*) AS TOTAL_SESSIONS,
       SUM(CASE WHEN STATUS = 'ACTIVE' THEN 1 ELSE 0 END) AS ACTIVE_SESSIONS,
       SUM(CASE WHEN STATUS = 'INACTIVE' THEN 1 ELSE 0 END) AS INACTIVE_SESSIONS,
       SUM(CASE WHEN STATUS = 'KILLED' THEN 1 ELSE 0 END) AS KILLED_SESSIONS
FROM   V$SESSION
WHERE  TYPE = 'USER'
GROUP BY USERNAME
ORDER BY TOTAL_SESSIONS DESC;
```

#### 4.8.2 当前 ACTIVE 会话（长时间活跃候选）

> **版本 >= 23.4.14**：`LAST_CALL_ET` 仅作会话活跃持续时间辅助，不冒充 SQL 执行时长，优先以 `EXEC_START_TIME` 判断当前 SQL 开始时间

```sql
-- 当前 ACTIVE 用户会话（版本 >= 23.4.14，LAST_CALL_ET 仅作会话活跃持续时间辅助，不冒充 SQL 执行时长）
-- 优先以 EXEC_START_TIME 判断当前 SQL 开始时间，LAST_CALL_ET 作为辅助参考
SELECT SID,
       SERIAL#,
       USERNAME,
       STATUS,
       SQL_ID,
       PREV_SQL_ID,
       WAIT_EVENT,
       WAIT_CLASS,
       EXEC_START_TIME,
       LAST_CALL_ET,
       PROGRAM,
       OSUSER,
       MACHINE,
       IP_ADDRESS,
       LOGON_TIME
FROM   V$SESSION
WHERE  STATUS = 'ACTIVE'
  AND  TYPE = 'USER'
ORDER BY EXEC_START_TIME ASC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 回退查询：若 LAST_CALL_ET 字段不存在（版本 < 23.4.14），改用 EXEC_START_TIME 排序
SELECT SID,
       SERIAL#,
       USERNAME,
       STATUS,
       SQL_ID,
       PREV_SQL_ID,
       WAIT_EVENT,
       WAIT_CLASS,
       EXEC_START_TIME,
       PROGRAM,
       OSUSER,
       MACHINE,
       IP_ADDRESS,
       LOGON_TIME
FROM   V$SESSION
WHERE  STATUS = 'ACTIVE'
  AND  TYPE = 'USER'
ORDER BY EXEC_START_TIME ASC
FETCH FIRST :top_n ROWS ONLY;
```

#### 4.8.3 KILLED 会话（残留 KILLED 状态会话）

```sql
-- KILLED 状态会话（可能存在未清理的残留会话）
SELECT SID,
       SERIAL#,
       USERNAME,
       STATUS,
       SQL_ID,
       PREV_SQL_ID,
       PROGRAM,
       OSUSER,
       MACHINE,
       IP_ADDRESS,
       LOGON_TIME
FROM   V$SESSION
WHERE  STATUS = 'KILLED'
ORDER BY LOGON_TIME ASC;
```

> **巡检原则**：
> - **只读分析，不 KILL SESSION**（不执行 `ALTER SYSTEM KILL SESSION` / `DISCONNECT SESSION`）
> - 当前会话巡检为**轻量健康检查**：关注 USER / ACTIVE / KILLED 会话数量与分布、长时间活跃候选
> - **长时间活跃候选仅作为提示**，不冒充"当前 SQL 已运行 X 秒"的精确结论，优先展示 `EXEC_START_TIME` 由用户结合当前时间判断
> - **本 Skill 不深度分析 SQL 负载 / 执行计划 / 等待事件根因**（交由 `db-yashandb-diagnose-perf` 与 `db-yashandb-diagnose-slow-query`）

---

## 五、与其他 Skill 的职责边界

本 Skill 是"**日常健康巡检**"，不是深度性能诊断 / 高负载 SQL 分析 / 历史性能区间分析 / 死锁 trace 解析。

| 发现 | 建议进入 |
|------|---------|
| 当前性能瓶颈方向需要深度诊断 | `db-yashandb-diagnose-perf`（综合性能诊断） |
| 高负载 SQL 需要深度诊断（执行计划 / AUTOTRACE / 慢 SQL 根因） | `db-yashandb-diagnose-slow-query` |
| 历史某时间段性能异常需要区间分析 | `db-yashandb-diagnose-awr`（AWR 报告解读） |
| 发现死锁线索 / 死锁 trace 需要解析 | `db-yashandb-diagnose-deadlock`（死锁 trace 解析 / 等待环重建） |
| 参数 / 资源调优需求 | 参数调优类 Skill |
| 索引设计需求 | 索引设计类 Skill |
| 统计信息刷新需求 | 统计刷新类 Skill |
| 备份策略调整 / 恢复演练 | 提示用户由具备权限的运维人员通过 yasrman / YCM 等工具处理 |
| 主备修复 / switchover / failover | 提示用户由具备权限的运维人员处理（本 Skill 不执行） |

**本 Skill 不复制上述专项 Skill 的完整诊断流程**。特别禁止：
- 深度性能诊断（不分析等待事件根因 / SQL 执行计划 / Buffer Pool / VM / Redo / Plan Cache）
- 慢 SQL 深度诊断（不查 `V$SQL_PLAN` / 不 `EXPLAIN` / 不解读 AUTOTRACE）
- AWR 区间分析（不调用 `DBMS_AWR.AWR_REPORT`、不分析快照区间差值）
- 死锁 trace 解析（不解析 Deadlock graph / 不重建等待环）
- 自动修复 / 自动调优 / 自动备份 / 自动归档 / 自动 COMPILE / 自动 KILL

---

## 六、风险分级与处理建议（参考，不执行）

> **风险分级原则**：基于实际状态、组织阈值或明确证据判断，**不得凭空设计 YashanDB 官方不存在的固定阈值**。"无记录"必须结合上下文解释。

### 6.1 风险分级示例（基于官方字段值与上下文）

| 维度 | 字段 / 证据 | 风险等级 | 处理建议（参考，不执行） |
|------|-----------|---------|----------------------|
| 数据库状态 | `V$DATABASE.STATUS = 'NORMAL'` | 正常 | 无需处理 |
| 数据库状态 | `V$DATABASE.STATUS = 'NEED REPAIR'` / `'REDO MISMATCH'` | 异常 | 由具备权限的运维检查备库状态与日志匹配情况，必要时重建备库 |
| 数据库状态 | `V$DATABASE.STATUS = 'ABNORMAL'` | 严重 | 立即介入，结合 `V$DIAG_INCIDENT` 与告警日志定位故障原因，修复故障后再消除异常状态（本 Skill 不执行 `ALTER DATABASE CONVERT TO NORMAL`） |
| 实例状态 | `V$INSTANCE.STATUS = 'OPEN'` 且 `DATABASE_STATUS = 'ACTIVE'` | 正常 | 无需处理 |
| 实例状态 | `V$INSTANCE.STATUS = 'CLOSED'` | 严重 | 数据库进程正在启动，若非启动过程中需立即介入 |
| 实例状态 | `V$INSTANCE.STATUS = 'MOUNTED'` / `'STARTED'`（且本应为 OPEN） | 异常 | 由具备权限的运维确认是否预期状态，必要时执行 `ALTER DATABASE OPEN`（本 Skill 不执行） |
| 数据文件 | `V$DATAFILE.STATUS = 'online'` | 正常 | 无需处理 |
| 数据文件 | `V$DATAFILE.STATUS = 'offline'` | 异常 | 由具备权限的运维确认是否预期离线，必要时恢复数据文件（本 Skill 不执行恢复） |
| 数据文件 | `V$DATAFILE.STATUS = 'recover'` | 异常 | 数据文件不可用，需要恢复；由具备权限的运维处理（本 Skill 不执行 `RECOVER`） |
| 数据文件空间 | `AUTO_EXTEND = 'OFF'` 且 `FREE_BYTES` 较少 | 关注 | 由具备权限的运维结合组织空间阈值判断是否需要扩容或开启 `AUTO_EXTEND`（本 Skill 不执行 `ALTER TABLESPACE ... ADD/RESIZE DATAFILE`） |
| 无效对象 | 存在 `STATUS='INVALID'` 且 `DATABASE_MAINTAINED='N'` 的用户对象 | 关注 | 由具备权限的开发 / DBA 确认是否需要 `ALTER ... COMPILE`（本 Skill 不自动 COMPILE） |
| 无效对象 | 存在 `STATUS='INVALID'` 且 `DATABASE_MAINTAINED='Y'` 的系统对象 | 关注或异常 | 由具备权限的 DBA 评估是否影响核心功能，必要时联系厂商支持 |
| 诊断事件 | 存在 `V$DIAG_INCIDENT` 事件但 `V$DATABASE.STATUS = 'NORMAL'` | 关注 | 由具备权限的运维结合 `ERROR_COMMENTS` / `ERROR_MESSAGE` 评估是否需要处理，必要时查看告警日志 |
| 诊断事件 | `V$DATABASE.STATUS = 'ABNORMAL'` 且 `V$DIAG_INCIDENT` 有对应事件 | 严重 | 立即介入，按事件描述定位故障原因 |
| 归档 | `LOG_MODE = 'ARCHIVELOG'` 且最近有归档记录 | 正常 | 无需处理 |
| 归档 | `LOG_MODE = 'NOARCHIVELOG'` | 关注 | 由具备权限的运维结合是否配置主备、是否有备份策略评估是否需要开启归档（本 Skill 不执行 `ALTER DATABASE ARCHIVELOG`） |
| 归档 | `LOG_MODE = 'ARCHIVELOG'` 但无归档记录 | 关注 | 由具备权限的运维确认是否从未发生日志切换或归档进程异常 |
| 主备 / HA（主库侧） | `V$ARCHIVE_DEST_STATUS`：`CONNECTION = 'CONNECTED'` 且 `STATUS = 'NORMAL'` 且 `SYNCHRONIZED = 'YES'` 且 `GAP_STATUS = 'NO GAP'` | 正常 | 无需处理 |
| 主备 / HA（主库侧） | `V$ARCHIVE_DEST_STATUS`：`CONNECTION = 'DISCONNECTED'` 或 `STATUS = 'NEED REPAIR'` 或 `GAP_STATUS = 'HAS GAP'` | 异常 | 由具备权限的运维检查备库连接与状态，必要时修复备库（本 Skill 不执行 repair / switchover / failover） |
| 主备 / HA（主库侧） | `V$ARCHIVE_DEST_STATUS`：`STATUS = 'PENDING'` 或 `SYNCHRONIZED = 'NO'` | 关注 | 由具备权限的运维观察是否自动恢复，必要时介入 |
| 主备 / HA（备库侧） | `V$REPLICATION_STATUS`：`CONNECTION = 'CONNECTED'` 且 `STATUS = 'NORMAL'` 且 `GAP_SEQ# = 0` | 正常 | 无需处理 |
| 主备 / HA（备库侧） | `V$REPLICATION_STATUS`：`CONNECTION = 'DISCONNECTED'` 或 `STATUS = 'NEED REPAIR'` 或 `GAP_SEQ# != 0` | 异常 | 由具备权限的运维检查与主库的连接和同步状态（本 Skill 不执行 repair / switchover / failover / BUILD DATABASE） |
| 主备 / HA（备库侧） | `V$REPLICATION_STATUS`：`TRANSPORT_LAG` / `APPLY_LAG` 非零（无组织 SLA 基线） | 关注 | 只报告实际值及相对情况；若组织有 SLA 基线，应基于 SLA 判定并标注依据 |
| 主备 / HA | 当前节点为没有下游备库的普通备库，`V$ARCHIVE_DEST_STATUS` 无记录 | 正常 | 无需处理（**无记录不直接判异常，需结合 `DATABASE_ROLE` 与环境 / 拓扑关系解释**） |
| 主备 / HA | 当前节点为主库，`V$REPLICATION_STATUS` 无记录 | 正常 | 无需处理（**主库侧没有备库侧记录，不能直接判数据库异常**） |
| 备份历史 | 最近备份时间符合组织 SLA | 正常 | 无需处理 |
| 备份历史 | 最近备份时间不符合组织 SLA（需基于组织 SLA 判定，不硬编码天数） | 关注或异常 | 由具备权限的运维通过 yasrman / YCM 等工具执行备份（本 Skill 不执行 `BACKUP`） |
| 备份历史 | `DBA_BACKUP_SET` 无记录且组织有备份 SLA | 异常 | 由具备权限的运维确认备份策略与执行情况 |
| 备份历史 | `DBA_BACKUP_SET` 无记录但备份由外部工具管理 | 关注 | 由具备权限的运维确认外部备份工具状态 |
| 当前会话 | USER 会话数量与历史基线一致 | 正常 | 无需处理 |
| 当前会话 | KILLED 状态会话残留较多 | 关注 | 由具备权限的运维评估是否需要清理（本 Skill 不执行 KILL） |
| 当前会话 | 长时间活跃候选较多 | 关注 | 导向 `db-yashandb-diagnose-perf` / `db-yashandb-diagnose-slow-query` 做深度诊断 |

### 6.2 表达方式（事实 / 推断 / 待确认）

> 所有结论统一采用"事实证据 → 推断 → 待确认项 → 处理建议"的表达方式，区分事实 / 推断 / 待确认：

- **事实**：直接来自官方视图字段的当前状态（如 `V$DATABASE.STATUS = 'ABNORMAL'`、`V$DATAFILE.STATUS = 'offline'`、`V$ARCHIVE_DEST_STATUS.CONNECTION = 'DISCONNECTED'`）
- **推断**：基于事实的逻辑推导（如"备库连接断开，可能影响主备同步"），需明确标注为推断
- **待确认**：需要其他信息源或具备权限的运维确认的事项（如"需结合告警日志确认故障原因"、"需结合组织 SLA 判定备份是否符合要求"、"需结合 OS 磁盘空间确认空间风险"）
- **处理建议**：仅作为参考建议，本 Skill **不执行任何变更操作**

---

## 异常处理
- **部署模式不支持某视图**：依据官方文档确认视图在当前部署模式下的可用性，不支持时明确提示并跳过该维度，不假设一定可用。
- **视图 / 字段不存在**：本 Skill 已依据 YashanDB 官方文档固定使用官方确认字段，**不在执行流程中依赖 `DESC` 命令前置确认**（`DESC` 属于客户端表结构查看能力，不能假设平台数据库驱动 / Agent 执行器一定支持）。如某个小版本字段确有差异，查询失败时按异常处理回退：明确版本条件或回退到更小的、官方确认稳定的字段集合，不杜撰不存在的字段。
- **`V$SESSION.LAST_CALL_ET` 字段不存在**（版本 < 23.4.14）：回退使用 `EXEC_START_TIME`（TIMESTAMP 类型）进行辅助判断，不使用未经确认的时间计算语法。`LAST_CALL_ET` 仅作会话活跃持续时间辅助指标，不冒充当前 SQL 精确执行时长。
- **`V$ARCHIVED_LOG.BACKUP_COUNT` 字段不存在**（版本 < 23.4.2）：回退为不包含 `BACKUP_COUNT` 的字段集合，**不要让 23.4.1 环境因为 `BACKUP_COUNT` 导致整项巡检失败**。`BACKUP_COUNT` 只表示归档日志已备份次数，不能单独代表整体数据库备份策略健康。
- **`DBA_BACKUP_SET` 字段差异**：23.4 版本无 `BS_STATUS` / `CON_ID` / `CON_UID` 字段（23.5 起引入），本 Skill 在 23.4 不假设存在这些字段；如查询失败按异常处理回退到 23.4 官方确认字段集合。
- **`DBA_BACKUP_SET.TYPE` 取值**：仅 `FULL` / `INCREMENTAL`，**不包含 `ARCHIVE` / `TABLESPACE`**；归档日志备份历史由 `DBA_ARCHIVE_BACKUPSET` 管理，表空间 / 数据文件备份历史由 `DBA_DATAFILE_BACKUPSET` 管理，职责不混淆。
- **`V$ARCHIVE_DEST_STATUS.SYNCHRONIZATION_STATUS` 为预留字段**：不作为判定依据，仅查询 `SYNCHRONIZED` / `GAP_STATUS` 等非预留字段。
- **HA 视图按节点角色选择**：主库侧（`DATABASE_ROLE=PRIMARY`）使用 `V$ARCHIVE_DEST_STATUS` / `GV$ARCHIVE_DEST_STATUS` 检查下游备库；备库侧（`DATABASE_ROLE=STANDBY` / `LOGICAL STANDBY`）使用 `V$REPLICATION_STATUS` / `GV$REPLICATION_STATUS` 检查与上游主库同步；级联备的上级备库可再用 `V$ARCHIVE_DEST_STATUS` 查看下游级联备。
- **`V$ARCHIVE_DEST_STATUS` 无记录**：不仅可能"未配置备库"，还可能因为当前连接的是没有下游备库的普通备库，**不得仅凭该视图无记录判断是否存在主备环境**。
- **`V$REPLICATION_STATUS` 无记录**：主库侧没有备库侧记录，**不能直接判数据库异常**；必须结合 `DATABASE_ROLE` + 环境 / 拓扑关系 + 当前查询所在节点角色解释。
- **`TRANSPORT_LAG` / `APPLY_LAG` 阈值**：只报告实际值及相对情况，**没有组织 SLA 或明确基线时不得硬编码"超过 X ms 就是异常"**。
- **`V$DATABASE.STATUS = 'ABNORMAL'`**：数据库处于异常状态，不能执行写操作；`OPEN_MODE` 与 `STATUS` 是两个独立字段，分别按实际查询结果展示，**不自行推断 `OPEN_MODE` 一定等于 `READ_ONLY`**。
- **`DBA_OBJECTS.OBJECT_TYPE` 字段类型**：`VARCHAR(18)`，取值采用数字编码表示对象类型（如 `1=TABLE`、`2=VIEW`、`14=PACKAGE`、`19=PACKAGE BODY`），**不得使用 `OBJECT_TYPE='TABLE'` 等字符串对象名称判断**；如需按类型过滤，应依据官方数字编码值处理，不得杜撰映射关系。
- **`V$DATAFILE.STATUS` 取值**：online / offline / recover 三种状态，`recover` 表示数据文件不可用、需要恢复；实际查询一旦返回 `recover`，**不得视为非法值或不存在的状态**；本 Skill 只报告，不执行 `RECOVER`。
- **"无记录"处理**：归档 / 主备 / 备份 / 诊断事件等维度无记录时，必须结合上下文（是否启用归档、当前节点角色、是否配置主备、是否有备份策略、自启动以来是否有严重错误）解释，不直接判异常。
- **单条查询失败不影响整体**：标记该维度异常后继续其余查询。
- **实例连接失败**：返回明确连接错误信息，不输出数据库原始异常堆栈。
- 本技能仅做只读查询与巡检，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出：数据库 / 部署模式信息、数据库 / 实例状态、数据文件与空间、无效对象、诊断事件、归档状态、主备 / HA 状态（仅当配置主备时）、备份历史、当前会话、总体状态、异常项与证据、风险等级（正常 / 关注 / 异常 / 严重）、处理建议（参考，不执行）、推断与待确认事项、推荐进入的下一专项 Skill，全程不执行任何变更操作。
- 输出中明确标注每个维度的"事实 / 推断 / 待确认"性质，"无记录"必须结合上下文解释。
- 输出中明确标注每个判定是基于官方字段值、组织阈值还是明确证据，**不出现 YashanDB 官方不存在的固定阈值**。
