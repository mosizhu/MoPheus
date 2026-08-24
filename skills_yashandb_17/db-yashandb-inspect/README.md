# db-yashandb-inspect

> YashanDB 日常只读健康巡检技能（safe_level: query）

## 一、能力简介

对 YashanDB 数据库 / 实例做**严格只读**的日常健康巡检，从以下维度只读采集当前状态并输出总体状态、异常项、证据、风险等级与处理建议：

1. 数据库 / 实例状态（`V$DATABASE` / `V$INSTANCE` / `GV$INSTANCE`）
2. 数据文件与空间（`V$DATAFILE`）
3. 无效对象（`DBA_OBJECTS`）
4. 诊断事件（`V$DIAG_INCIDENT`）
5. 归档状态（`V$ARCHIVED_LOG` / `GV$ARCHIVED_LOG`）
6. 主备 / HA（按节点角色选择视图：主库侧 `V$ARCHIVE_DEST_STATUS` / 备库侧 `V$REPLICATION_STATUS`，**仅当环境存在主备关系时**）
7. 备份历史（`DBA_BACKUP_SET`）
8. 当前会话（`V$SESSION`）

**定位**：日常健康巡检，不是深度性能诊断、不是高负载 SQL 分析、不是历史性能区间分析、不是死锁 trace 解析。

## 二、适用场景

- YashanDB 数据库 / 实例日常健康巡检
- 交付前 / 上线前健康检查
- 周期性健康评估与异常项快速定位
- 主备 / HA 状态、归档状态、备份历史的快速核查

## 三、触发话术示例

- "对 YashanDB 做日常健康巡检"
- "做一次只读的健康检查"
- "巡检 YashanDB 的状态、空间、无效对象、归档、主备、备份、会话"
- "交付前体检"
- "周期性健康评估"

## 四、入参说明

| 参数名 | 类型 | 是否必填 | 默认值 | 说明 |
|--------|------|---------|--------|------|
| `instance_host` | string | 是 | - | YashanDB 实例地址（host:port） |
| `top_n` | integer | 否 | 20 | TOP N 数量（异常对象 / 诊断事件 / 归档记录 / 当前会话等排名） |
| `check_focus` | string | 否 | `all` | 巡检重点：`all`（综合）/ `status` / `datafile` / `invalid_objects` / `incident` / `archive` / `ha` / `backup` / `session` |

## 五、安全边界（safe_level: query）

**严格只读**：仅做查询与巡检，输出建议不执行变更。

### 5.1 严格禁止的操作

- DDL / DML
- `ALTER SYSTEM` / `ALTER DATABASE` / `ALTER SESSION`
- `STARTUP` / `SHUTDOWN`
- KILL SESSION（不执行 `ALTER SYSTEM KILL SESSION` / `DISCONNECT SESSION`）
- `COMMIT` / `ROLLBACK`
- `BACKUP` / `RESTORE` / `RECOVER`
- 归档切换与清理（不执行 `ALTER SYSTEM SWITCH LOGFILE` / `ALTER SYSTEM ARCHIVE LOG` / 归档清理）
- 数据文件修改（不 `ALTER TABLESPACE ... ADD/DROP/RESIZE DATAFILE`、不 `ALTER DATABASE DATAFILE ...`）
- 对象编译 / 删除（不执行 `ALTER ... COMPILE`、不 `DROP` 任何对象）
- `switchover` / `failover` / `repair`（不执行 `ALTER DATABASE ... TO STANDBY/PRIMARY`、不执行备库重建）
- 参数修改（不执行 `ALTER SYSTEM SET` / `ALTER SESSION SET`）
- 自动修复 / 自动调优
- **OS 命令**：不执行 `yasboot` / `systemctl` / `df` / `du` / `ps` / `cat` 等

### 5.2 仅使用数据库只读视图

默认仅使用 YashanDB 官方动态视图与字典视图（`V$` / `GV$` / `DV$` / `DBA_*`），不依赖 OS 命令与文件读取。

## 六、YashanDB 技术依据（全部来自官方文档）

> 所有视图、字段、状态值与单位均依据 YashanDB 官方文档确认，未套用 Oracle / MySQL，未杜撰。

| 维度 | 视图 | 关键官方字段 |
|------|------|------------|
| 数据库信息 | `V$DATABASE` | `DATABASE_NAME` / `DATABASE_ROLE`（PRIMARY/STANDBY/LOGICAL STANDBY）/ `LOG_MODE`（ARCHIVELOG/NOARCHIVELOG）/ `OPEN_MODE`（READ_ONLY/READ_WRITE/MOUNTED）/ `STATUS`（NORMAL/NEED REPAIR/REDO MISMATCH/ABNORMAL）/ `PROTECTION_MODE` / `PROTECTION_LEVEL` / `SWITCHOVER_STATUS` / `CURRENT_SCN` / `FLASHBACK_ON` / `GUARD_STATUS` |
| 实例信息（本节点） | `V$INSTANCE` | `STATUS`（CLOSED/STARTED/MOUNTED/OPEN/OPEN UPGRADE）/ `VERSION` / `STARTUP_TIME` / `HOST_NAME` / `INSTANCE_NUMBER` / `INSTANCE_NAME` / `INSTANCE_ROLE`（MASTER_ROLE/NORMAL_ROLE）/ `DATABASE_STATUS`（ACTIVE/INSTANCE RECOVERY）/ `PARALLEL` |
| 集群范围实例信息 | `GV$INSTANCE` | `INST_ID` / `GROUP_ID` / `GROUP_NODE_ID` / `STATUS` / `VERSION` / `STARTUP_TIME` / `HOST_NAME` / `INSTANCE_NUMBER` / `INSTANCE_NAME` / `INSTANCE_ROLE` / `DATABASE_STATUS` |
| 数据文件 | `V$DATAFILE` | `ID` / `NAME` / `TS#` / `BLOCKS` / `BLOCK_SIZE`（字节）/ `BYTES`（字节）/ `STATUS`（online/offline/recover）/ `RELATIVE_FNO` / `AUTO_EXTEND` / `NEXT_SIZE` / `MAX_SIZE` / `FREE_BLOCKS` / `DISK_BYTES` / `CREATION_TIME` |
| 无效对象 | `DBA_OBJECTS` | `OWNER` / `OBJECT_NAME` / `OBJECT_ID` / `OBJECT_TYPE`（VARCHAR(18)，取值采用数字编码表示对象类型）/ `STATUS`（VALID/INVALID）/ `DATABASE_MAINTAINED`（Y/N）/ `CREATED` / `LAST_DDL_TIME` |
| 诊断事件 | `V$DIAG_INCIDENT` | `INCIDENT_ID` / `PROBLEM_ID` / `SESSION_ID` / `CREATE_TIME` / `FLOOD_CONTROL_NUMBER` / `ERROR_NUMBER` / `ERROR_ARGUMENT` / `ERROR_COMMENTS` / `ERROR_MESSAGE` |
| 归档记录 | `V$ARCHIVED_LOG` / `GV$ARCHIVED_LOG` | `NAME` / `SEQUENCE#` / `THREAD#` / `FIRST_CHANGE#` / `FIRST_TIME` / `NEXT_CHANGE#` / `NEXT_TIME` / `BLOCKS` / `BLOCK_SIZE` / `COMPLETION_TIME` / `STATUS`（A=Available）/ `ARCHIVED` / `DELETED` / `REGISTRAR` / `COMPRESSED`（**`BACKUP_COUNT` 自 23.4.2 起新增，< 23.4.2 不假设存在**） |
| 主备 / HA（主库侧） | `V$ARCHIVE_DEST_STATUS` / `GV$ARCHIVE_DEST_STATUS` | `DEST_ID` / `DEST_NAME` / `CONNECTION`（CONNECTED/DISCONNECTED）/ `STATUS`（NORMAL/PENDING/NEED REPAIR/UNKNOWN）/ `DATABASE_MODE` / `RECEIVED_SEQ#` / `APPLIED_SEQ#` / `SYNCHRONIZED`（YES/NO）/ `GAP_STATUS`（NO GAP/HAS GAP）/ `DB_UNIQUE_NAME` / `DISCONNECT_TIME`（主库侧查看下游备库；级联备上级备库也可查看其下游级联备） |
| 主备 / HA（备库侧） | `V$REPLICATION_STATUS` / `GV$REPLICATION_STATUS` | `THREAD#` / `CONNECTION`（CONNECTED/DISCONNECTED）/ `STATUS`（NORMAL/NEED REPAIR）/ `PEER_ROLE` / `PEER_MODE` / `PEER_ADDR` / `PEER_POINT` / `PEER_LFN` / `RECEIVED_POINT` / `RECEIVED_LFN` / `APPLIED_POINT` / `APPLIED_LFN` / `TRANSPORT_LAG`（毫秒）/ `APPLY_LAG`（毫秒）/ `APPLY_FINISH_TIME`（毫秒）/ `GAP_SEQ#`（0=无 GAP）/ `ERROR` / `TIME_SINCE_LAST_MSG`（秒）（备库侧查看与上游主库的 redo 传输 / 回放状态） |
| 全库备份历史 | `DBA_BACKUP_SET` | `RECID#` / `START_TIME` / `COMPLETION_TIME` / `TYPE`（**仅 FULL/INCREMENTAL**）/ `INCREMENT_LEVEL`（0/1）/ `INCREMENT_ID#` / `PATH` / `TAG` / `BS_KEY` / `INPUT_BYTES` / `OUTPUT_BYTES` / `COMPRESS_ALGO` / `ENCRYPT_ALGO` / `CHECKPOINT_TIME` / `CHECKPOINT_SCN` |
| 归档备份历史（可选补充） | `DBA_ARCHIVE_BACKUPSET` | `RECID#` / `INSTANCE_NUMBER#` / `START_TIME` / `COMPLETION_TIME` / `TYPE`（FULL/INCREMENTAL/ARCHIVE）/ `PATH` / `TAG` / `COMPRESS_ALGO` / `ENCRYPT_ALGO` / `INPUT_BYTES` / `OUTPUT_BYTES` / `SEQUENCE_BEGIN#` / `SEQUENCE_END#` / `MIN_FIRST_CHANGE#` / `MAX_NEXT_CHANGE#` |
| 表空间 / 数据文件备份历史（可选补充） | `DBA_DATAFILE_BACKUPSET` | `RECID#` / `START_TIME` / `COMPLETION_TIME` / `TYPE`（FULL/INCREMENTAL）/ `INCREMENT_LEVEL` / `INCREMENT_ID#` / `PATH` / `TAG` / `FILE#` / `TS#` / `TSNAME` / `BS_KEY` / `CHECKPOINT_TIME` / `CHECKPOINT_SCN` |
| 当前会话 | `V$SESSION` | `SID` / `SERIAL#` / `USERNAME` / `STATUS`（ACTIVE/INACTIVE/KILLED）/ `SQL_ID` / `PREV_SQL_ID` / `WAIT_EVENT` / `WAIT_CLASS` / `EXEC_START_TIME` / `LAST_CALL_ET` / `PROGRAM` / `OSUSER` / `MACHINE` / `IP_ADDRESS` / `TYPE`（USER/BACKGROUND）/ `LOGON_TIME` |

## 七、V$ / GV$ / DV$ 作用域（依据 YashanDB 官方定义）

| 前缀 | 作用域 | 适用说明 |
|------|--------|---------|
| `V$` | 当前实例节点数据，**所有部署形态一致** | 单机 / 共享集群单节点 / 分布式节点本节点 |
| `GV$` | 单机等同 `V$`；共享集群汇聚所有实例（`INST_ID` 区分）；分布式 CN 节点汇聚所有节点，其他节点等同 `V$` | 按部署形态不同语义有别 |
| `DV$` | **仅分布式部署存在**，查询所有节点汇聚数据 | 仅分布式部署 |

**关键约束**：
- 单机不能假设需要 `DV$`
- 共享集群环境不能只看单节点 `V$` 就声称代表整个集群
- 分布式环境选择 `GV$` / `DV$` 时必须符合官方语义
- **`GV$` 不允许与 `DV$` 做关联查询**
- **分布式环境下 `GV$` 暂时不能与用户表关联**
- 如果某视图没有对应 `GV$` / `DV$` 版本，不得自行杜撰

## 八、实例标识规则（非"部署模式判断"）

> **重要**：`INSTANCE_NUMBER = 1` 本身**不能证明数据库一定是单机部署**。部署模式应来自明确的环境 / 拓扑 / 平台连接信息；在已知部署模式后，再根据官方规则选择 `INSTANCE_NUMBER` 或 `GROUP_ID` / `GROUP_NODE_ID` 作为实例标识。**不得仅凭 `INSTANCE_NUMBER` 反推出产品部署形态**。

| 部署模式 | 实例标识规则（已知部署模式后适用） |
|---------|--------------------------------|
| 单机部署 | `INSTANCE_NUMBER = 1`（仅在已知单机部署后使用，不作为反推部署模式的依据） |
| 共享集群部署 | 取 `GV$INSTANCE.INSTANCE_NUMBER`，并以 `INST_ID` 区分不同实例 |
| 分布式集群部署 | 取 `GV$INSTANCE.INSTANCE_NUMBER` |
| 存算一体分布式集群部署 | 取 `GV$INSTANCE.GROUP_ID` 与 `GROUP_NODE_ID` 拼接，格式如 `'3-1'` |

## 九、风险分级（基于实际状态 / 组织阈值 / 明确证据）

> **不得凭空设计 YashanDB 官方不存在的固定阈值**。"无记录"必须结合上下文解释。

| 分级 | 含义 | 示例 |
|------|------|------|
| **正常** | 状态符合预期，无异常 | `V$DATABASE.STATUS=NORMAL`、`V$INSTANCE.STATUS=OPEN` 且 `DATABASE_STATUS=ACTIVE`、`V$DATAFILE.STATUS=online`、主库侧 `V$ARCHIVE_DEST_STATUS` 中 `CONNECTION=CONNECTED` 且 `STATUS=NORMAL` 且 `SYNCHRONIZED=YES` 且 `GAP_STATUS=NO GAP`、备库侧 `V$REPLICATION_STATUS` 中 `CONNECTION=CONNECTED` 且 `STATUS=NORMAL` 且 `GAP_SEQ#=0`（仅当配置主备时） |
| **关注** | 状态偏离预期但未到异常，需结合上下文判断或持续观察 | `LOG_MODE=NOARCHIVELOG`（需结合是否配置主备、是否有备份策略）、`AUTO_EXTEND=OFF` 且剩余空间较少、最近一次全量备份距今较久（需结合组织 SLA）、存在少量 `INVALID` 用户对象、存在历史 `V$DIAG_INCIDENT` 事件但当前 `V$DATABASE.STATUS=NORMAL`、备库侧 `TRANSPORT_LAG` / `APPLY_LAG` 非零但无组织 SLA 基线（只报告实际值） |
| **异常** | 状态明显异常，需及时处理 | `V$DATABASE.STATUS` 为 `NEED REPAIR` / `REDO MISMATCH` / `ABNORMAL`、`V$DATAFILE.STATUS=offline`、`V$DATAFILE.STATUS=recover`（数据文件不可用，需要恢复）、主库侧 `V$ARCHIVE_DEST_STATUS` 中 `CONNECTION=DISCONNECTED` 或 `STATUS=NEED REPAIR` 或 `GAP_STATUS=HAS GAP`、备库侧 `V$REPLICATION_STATUS` 中 `CONNECTION=DISCONNECTED` 或 `STATUS=NEED REPAIR` 或 `GAP_SEQ# != 0`（仅当配置主备时） |
| **严重** | 状态严重异常，可能影响业务连续性或数据安全 | `V$DATABASE.STATUS=ABNORMAL`（数据库处于异常状态，不能执行写操作；`OPEN_MODE` 与 `STATUS` 是两个独立字段，不自行推断 `OPEN_MODE=READ_ONLY`）、`V$INSTANCE.STATUS` 非 `OPEN`（如 `CLOSED` / `STARTED` / `MOUNTED` 且本应为 `OPEN`）、`V$INSTANCE.DATABASE_STATUS=INSTANCE RECOVERY` 长时间未恢复、主备 `NEED REPAIR` 且无可用备库 |

### 9.1 "无记录"特别要求

**"无记录"不一定等于异常**，必须结合上下文解释：

| 视图 / 维度 | 无记录的合理场景 | 不应直接判异常的前提 |
|------------|---------------|-------------------|
| `V$ARCHIVED_LOG` | `V$DATABASE.LOG_MODE=NOARCHIVELOG`，未启用归档 | 需先确认是否启用归档 |
| `V$ARCHIVE_DEST_STATUS` / `GV$ARCHIVE_DEST_STATUS` | 当前节点为主库且未配置下游备库；或当前节点为没有下游级联备的普通备库 | 需先确认 `DATABASE_ROLE` 与环境 / 拓扑关系；不得仅凭该视图无记录判断是否存在主备环境 |
| `V$REPLICATION_STATUS` / `GV$REPLICATION_STATUS` | 当前节点为主库（主库侧没有备库侧记录） | 不能直接判数据库异常；需结合 `DATABASE_ROLE` 与环境 / 拓扑关系解释 |
| `DBA_BACKUP_SET` | 从未执行过备份 / 新建库 / 备份策略由外部工具（如 yasrman catalog）管理 | 需结合组织是否有备份 SLA |
| `V$DIAG_INCIDENT` | 自实例启动以来无严重错误 | 应结合 `V$DATABASE.STATUS` 综合判断 |
| `DBA_OBJECTS` 中 `STATUS='INVALID'` | 数据库中无无效对象 | 直接判正常 |

### 9.2 主备 / HA 巡检流程（按节点角色选择视图）

> **依据 YashanDB 官方"高可用日常监控"**：先通过 `V$DATABASE.DATABASE_ROLE` 与环境 / 拓扑信息确认当前节点角色，再按角色选择视图。

1. **第一步**：通过 `V$DATABASE.DATABASE_ROLE` 确认当前节点角色
   - `DATABASE_ROLE=PRIMARY` → 当前节点为主库
   - `DATABASE_ROLE=STANDBY` / `LOGICAL STANDBY` → 当前节点为备库

2. **第二步（主库侧，`DATABASE_ROLE=PRIMARY` 且配置下游备库）**：
   - 使用 `V$ARCHIVE_DEST_STATUS` / `GV$ARCHIVE_DEST_STATUS` 检查下游备库状态（`CONNECTION` / `STATUS` / `SYNCHRONIZED` / `GAP_STATUS` 等）
   - 级联备场景中，上级备库若存在下游级联备，也可通过该视图查看其下游备库

3. **第三步（备库侧，`DATABASE_ROLE=STANDBY` / `LOGICAL STANDBY`）**：
   - 使用 `V$REPLICATION_STATUS` / `GV$REPLICATION_STATUS` 检查与上游主库的 redo 传输 / 回放状态（`CONNECTION` / `STATUS` / `TRANSPORT_LAG` / `APPLY_LAG` / `GAP_SEQ#` 等）
   - 若该备库同时是级联备的上级节点，可再使用 `V$ARCHIVE_DEST_STATUS` 检查其下游级联备

4. **"无记录"特别修正**：
   - `V$ARCHIVE_DEST_STATUS` 无记录不仅可能"未配置备库"，还可能因为当前连接的是没有下游备库的普通备库
   - `V$REPLICATION_STATUS` 在主库侧没有备库侧记录，不能直接判数据库异常
   - 必须结合 `DATABASE_ROLE` + 环境 / 拓扑关系 + 当前查询所在节点角色解释

5. **`TRANSPORT_LAG` / `APPLY_LAG` 阈值**：只报告实际值及相对情况，**没有组织 SLA 或明确基线时不得硬编码"超过 X ms 就是异常"**

6. **HA 巡检安全边界**：禁止 `BUILD DATABASE` / `repair` / `switchover` / `failover` / 参数修改 / 会话终止 / 任何修复操作

## 十、`LAST_CALL_ET` 语义（沿用已完成 Skill 的正确语义）

> 在 YashanDB 23.4.14+ 中，`V$SESSION.LAST_CALL_ET` 表示"会话最近一次调用的执行时间"（单位：秒）：
> - 若会话 `STATUS = 'ACTIVE'`，该值表示会话变为活跃状态以来经过的时间
> - 若会话 `STATUS = 'INACTIVE'`，该值表示会话变为非活跃状态以来经过的时间

**它不能无条件等同于"当前 SQL 已执行多久"**：会话进入活跃状态后可能执行多条 SQL，或等待资源、或处于网络交互，`LAST_CALL_ET` 反映的是"会话活跃持续时间"，不等于"当前 SQL 精确执行时长"。

因此本 Skill：
- **不输出**"`LAST_CALL_ET=120s`，所以当前 SQL 已运行 120 秒"这种确定性结论
- **优先展示 `EXEC_START_TIME`**（当前 SQL 开始执行时间，TIMESTAMP 类型）
- `LAST_CALL_ET` 仅作为会话活跃持续时间辅助指标
- 版本 < 23.4.14 时字段可能不存在，回退使用 `EXEC_START_TIME` 进行辅助判断

## 十一、与其他 Skill 的职责边界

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
| 备份策略调整 / 恢复演练 | 由具备权限的运维人员通过 yasrman / YCM 等工具处理（本 Skill 不执行） |
| 主备修复 / switchover / failover | 由具备权限的运维人员处理（本 Skill 不执行） |

**本 Skill 不复制上述专项 Skill 的完整诊断流程**。特别禁止：
- 深度性能诊断（不分析等待事件根因 / SQL 执行计划 / Buffer Pool / VM / Redo / Plan Cache）
- 慢 SQL 深度诊断（不查 `V$SQL_PLAN` / 不 `EXPLAIN` / 不解读 AUTOTRACE）
- AWR 区间分析（不调用 `DBMS_AWR.AWR_REPORT`、不分析快照区间差值）
- 死锁 trace 解析（不解析 Deadlock graph / 不重建等待环）
- 自动修复 / 自动调优 / 自动备份 / 自动归档 / 自动 COMPILE / 自动 KILL

## 十二、表达方式（事实 / 推断 / 待确认）

所有结论统一采用"事实证据 → 推断 → 待确认项 → 处理建议"的表达方式：

- **事实**：直接来自官方视图字段的当前状态（如 `V$DATABASE.STATUS = 'ABNORMAL'`、`V$DATAFILE.STATUS = 'offline'`、`V$ARCHIVE_DEST_STATUS.CONNECTION = 'DISCONNECTED'`）
- **推断**：基于事实的逻辑推导（如"备库连接断开，可能影响主备同步"），需明确标注为推断
- **待确认**：需要其他信息源或具备权限的运维确认的事项（如"需结合告警日志确认故障原因"、"需结合组织 SLA 判定备份是否符合要求"、"需结合 OS 磁盘空间确认空间风险"）
- **处理建议**：仅作为参考建议，本 Skill **不执行任何变更操作**

## 十三、输出示例

```
========================================
YashanDB 日常健康巡检报告
========================================

【巡检范围】all
【实例地址】192.168.1.10:1688
【巡检时间】2026-08-20 10:30:00

----------------------------------------
一、数据库 / 部署模式信息（事实）
----------------------------------------
- DATABASE_NAME: yasdb
- DATABASE_ROLE: PRIMARY
- LOG_MODE: ARCHIVELOG
- OPEN_MODE: READ_WRITE
- VERSION: 23.4.14.x
- INSTANCE_NUMBER: 1
- INSTANCE_NAME: yasdb1
- 部署模式: 单机部署（来源：环境 / 拓扑信息，非 INSTANCE_NUMBER 反推）

----------------------------------------
二、数据库 / 实例状态（事实）
----------------------------------------
- V$DATABASE.STATUS: NORMAL  → 正常
- V$INSTANCE.STATUS: OPEN    → 正常
- V$INSTANCE.DATABASE_STATUS: ACTIVE  → 正常
- STARTUP_TIME: 2026-08-19 08:00:00

----------------------------------------
三、数据文件与空间（事实 + 推断）
----------------------------------------
共 8 个数据文件，全部 online。
- USERS 表空间数据文件 1：BYTES=10GB，FREE_BYTES=2GB，USED_PCT=80.00%，AUTO_EXTEND=ON，MAX_SIZE=32GB
  → 推断：当前空间充足，AUTO_EXTEND=ON 且 MAX_SIZE 充足可缓解未来空间增长
  → 待确认：实际可用磁盘空间需由具备 OS 权限的运维确认（本巡检不执行 df）
- SYSTEM 表空间数据文件：BYTES=2GB，FREE_BYTES=500MB，AUTO_EXTEND=ON，MAX_SIZE=10GB  → 关注

----------------------------------------
四、无效对象（事实）
----------------------------------------
共 3 个 INVALID 对象（均为用户对象，DATABASE_MAINTAINED=N）：
- OWNER=APPUSER, OBJECT_NAME=PKG_REPORT, OBJECT_TYPE=14(PACKAGE), OBJECT_ID=12345
- OWNER=APPUSER, OBJECT_NAME=PKG_REPORT_BODY, OBJECT_TYPE=19(PACKAGE BODY), OBJECT_ID=12346
- OWNER=APPUSER, OBJECT_NAME=VW_SUMMARY, OBJECT_TYPE=2(VIEW), OBJECT_ID=12347
→ 关注：用户对象 INVALID 可能影响业务逻辑
→ 处理建议（参考，不执行）：由具备权限的开发 / DBA 评估后执行 ALTER ... COMPILE

----------------------------------------
五、诊断事件（事实）
----------------------------------------
最近 20 条诊断事件中，有 2 条 ERROR_NUMBER=600 的事件：
- INCIDENT_ID=1001, CREATE_TIME=2026-08-20 09:15:00, ERROR_COMMENTS=...
- INCIDENT_ID=1002, CREATE_TIME=2026-08-20 09:20:00, ERROR_COMMENTS=...
→ 关注：当前 V$DATABASE.STATUS=NORMAL，事件为历史记录
→ 待确认：需结合告警日志确认是否需要进一步处理（本巡检不读取告警日志文件）

----------------------------------------
六、归档状态（事实）
----------------------------------------
LOG_MODE=ARCHIVELOG，最近归档记录：
- SEQUENCE#=12345, COMPLETION_TIME=2026-08-20 10:25:00, STATUS=A, ARCHIVED=YES, DELETED=NO
→ 正常

----------------------------------------
七、主备 / HA 状态（事实 + 推断）
----------------------------------------
DATABASE_ROLE=PRIMARY（当前节点为主库）。
V$ARCHIVE_DEST_STATUS 无记录。
→ 正常（无记录不直接判异常；主库未配置下游备库，或当前节点为没有下游备库的普通备库；需结合 DATABASE_ROLE 与环境 / 拓扑关系解释）

----------------------------------------
八、备份历史（事实）
----------------------------------------
最近一次全量备份：COMPLETION_TIME=2026-08-19 02:00:00, TYPE=FULL, BS_KEY=100
最近一次增量备份：COMPLETION_TIME=2026-08-20 02:00:00, TYPE=INCREMENTAL, INCREMENT_LEVEL=1, BS_KEY=101
→ 待确认：是否符合组织备份 SLA 需由运维确认（本巡检不硬编码"超过几天就是严重异常"）

----------------------------------------
九、当前会话（事实）
----------------------------------------
USER 会话：50（ACTIVE: 5, INACTIVE: 43, KILLED: 2）
BACKGROUND 会话：30
- KILLED 残留会话 2 个：SID=123, SID=456
  → 关注：KILLED 状态会话残留较多
  → 处理建议（参考，不执行）：由具备权限的运维评估是否需要清理（本巡检不执行 KILL）
- 长时间活跃候选（TOP 5，按 EXEC_START_TIME 排序）：
  SID=200, USERNAME=APPUSER, SQL_ID=abc123, EXEC_START_TIME=2026-08-20 10:25:00, WAIT_EVENT=enq: TX - row lock contention
  → 关注：长时间活跃候选，可能涉及锁等待
  → 建议进入：db-yashandb-diagnose-perf（综合性能诊断）/ db-yashandb-diagnose-slow-query（慢 SQL 深度诊断）

----------------------------------------
十、总体状态与异常项汇总
----------------------------------------
【总体状态】关注
【异常项】
  - 3 个 INVALID 用户对象（关注）
  - 2 条 ERROR_NUMBER=600 诊断事件（关注，需结合告警日志确认）
  - 2 个 KILLED 残留会话（关注）
【风险等级】关注
【待确认事项】
  - OS 磁盘可用空间（需具备 OS 权限的运维确认）
  - 诊断事件是否需要进一步处理（需结合告警日志）
  - 备份是否符合组织 SLA（需运维确认）
【处理建议】（参考，不执行）
  - INVALID 对象：由开发 / DBA 评估后 COMPILE
  - KILLED 残留会话：由运维评估是否清理
  - 长时间活跃会话：进入 db-yashandb-diagnose-perf / db-yashandb-diagnose-slow-query
【推荐进入的下一专项 Skill】
  - 当前性能瓶颈：db-yashandb-diagnose-perf
  - 高负载 SQL：db-yashandb-diagnose-slow-query
  - 历史性能区间：db-yashandb-diagnose-awr
  - 死锁线索：db-yashandb-diagnose-deadlock

========================================
本巡检为严格只读（safe_level: query），未执行任何变更操作。
========================================
```

## 十四、版本记录

| 版本 | 日期 | 变更说明 |
|------|------|---------|
| v1.0.0 | 2026-08-20 | 初始版本：覆盖数据库 / 实例状态、数据文件与空间、无效对象、诊断事件、归档状态、主备 / HA、备份历史、当前会话等 8 个维度的只读健康巡检 |
| v1.0.1 | 2026-08-20 | 修订：主备 / HA 巡检按节点角色选择视图（主库侧 V$ARCHIVE_DEST_STATUS / 备库侧 V$REPLICATION_STATUS），处理级联备上下游关系；修正 V$ARCHIVE_DEST_STATUS / V$REPLICATION_STATUS 无记录判定；TRANSPORT_LAG / APPLY_LAG 不硬编码固定阈值；修正 V$DATABASE.STATUS=ABNORMAL 描述（不再推断 OPEN_MODE=READ_ONLY） |
