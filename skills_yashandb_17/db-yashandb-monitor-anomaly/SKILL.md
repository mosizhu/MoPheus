---
name: "db-yashandb-monitor-anomaly"
description: "YashanDB 实时运行指标异常检测技能（指标异常识别）。核心能力：对当前数据库实例/集群的实时运行指标进行异常检测，基于官方明确状态、用户提供阈值、历史基线、多指标联合证据识别数据库运行中的异常状态、风险趋势与需进一步分析的问题，输出异常指标、证据、风险等级（正常/关注/异常/严重）与建议进入的专项 Skill。本 Skill 定位为'指标异常识别'，不替代实时指标采集（monitor-realtime）、综合性能诊断（diagnose-perf）、慢 SQL 分析、AWR 历史分析、自动修复。适用场景：当前运行指标异常识别、风险趋势发现、需进一步分析的问题分流。禁用场景：本技能严格只读（safe_level=query），不执行 DDL/DML、不 ALTER SYSTEM/SESSION/DATABASE、不 KILL SESSION、不 COMMIT/ROLLBACK、不 BACKUP/RESTORE/RECOVER/SWITCHOVER/FAILOVER、不修改任何数据库参数、不自动修复/自动调参/自动清理缓存/自动扩容、不执行 yasboot/systemctl/ps/top/df/du 等 OS 操作、不硬编码 YashanDB 官方不存在的固定阈值、不把累计值当实时异常指标、不虚构 Buffer Hit Ratio、不将 READ ONLY 直接判为异常。"
version: "v1.0.0"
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
    desc: "TOP N 数量（异常会话/等待事件等排名），默认 20"
  - name: "anomaly_scope"
    type: "string"
    required: false
    default: "all"
    desc: "异常检测范围：all（综合）/ session / wait / redo / memory / vm / buffer / ha"
support_db: yashandb
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-21"
---

# YashanDB 实时运行指标异常检测

本技能为严格只读的异常检测技能，对 YashanDB 当前数据库实例/集群的实时运行指标进行异常识别，基于官方明确状态、用户提供阈值、历史基线、多指标联合证据，输出异常指标、证据、风险等级与建议进入的专项 Skill。本技能不执行任何会改变数据库或会话状态的操作。

> **定位说明**：
> - 本 Skill 为"**指标异常识别**"，聚焦于"是否存在异常状态 / 是否需要关注 / 是否建议进入专项分析"的判定与分流。
> - **不替代**实时指标采集（`db-yashandb-monitor-realtime`，负责获取当前指标当前值）、综合性能诊断（`db-yashandb-diagnose-perf`，负责根因深度诊断）、慢 SQL 分析、AWR 历史分析、自动修复。
> - 发现具体异常方向后，建议进入对应专项 Skill 做深度诊断。
> - 本 Skill 基于当前时间点动态视图采集，明确区分**累计统计**与**当前瞬时状态 / 近期速率**，不把累计值当实时异常指标，不使用 sleep / 延时采样方法伪造速率。

---

## 一、核心能力

- **数据库状态异常识别**：查询 `V$DATABASE` / `V$INSTANCE` / `GV$INSTANCE`，依据官方状态字段（`STATUS` / `DATABASE_ROLE` / `OPEN_MODE` / `DATABASE_STATUS`）识别明确异常状态（如 `ABNORMAL` / `NEED REPAIR` / `REDO MISMATCH`），**不将 `READ ONLY` 直接判为异常**（需结合业务场景）
- **会话异常识别**：查询 `V$SESSION`，识别 `KILLED` 残留会话、异常长时间 `ACTIVE` 会话候选（以 `EXEC_START_TIME` 为准，`LAST_CALL_ET` 仅作会话活跃持续时间辅助），**不仅凭 `ACTIVE` 数量判定性能异常**
- **等待异常识别**：查询 `V$SESSION` 当前等待（`WAIT_EVENT` / `WAIT_CLASS`）与 `V$SYSTEM_EVENT` / `V$SYSTEM_WAIT_CLASS`，**明确 `SYSTEM_EVENT` / `SYSTEM_WAIT_CLASS` 为累计统计，非当前瞬时等待**，单位不同（毫秒 vs 微秒）不可混用
- **Redo 异常识别**：查询 `V$REDOSTAT`，依据 `REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED`（速率字段）与 `FREE_SPACE_SIZE`（当前剩余）判断 redo 空间是否明显不足、checkpoint 是否异常活跃、flush 是否明显变化，**严格区分速率字段与 `TOTAL_WRITE_SIZE` 累计字段，不把累计值当异常速度**
- **内存异常识别**：查询 `V$GLOBAL_MPOOL`，依据 `FREE_SIZE` / `POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES` 判断内存池是否接近耗尽、是否存在频繁扩展/回收迹象，**不仅凭 `USED_SIZE` 高判断异常**
- **VM 异常识别**：查询 `V$VMSTAT`，依据 `CURR_*`（当前状态）与 `*_COUNT`（累计统计）区分判断，**不将累计 swap 次数直接解释为当前 swap 速度**
- **Buffer Pool 异常识别**：查询 `V$BUFFER_POOL_STATISTICS`，依据 `NUM_TOTAL` / `NUM_RESIDENT` / `NUM_WRITE` 判断，**不虚构 Buffer Hit Ratio 字段**（该视图无此字段）
- **HA 异常识别**：沿用 inspect 已确认逻辑，主库侧 `V$ARCHIVE_DEST_STATUS` / 备库侧 `V$REPLICATION_STATUS`，关注 `CONNECTION` / `STATUS` / `SYNCHRONIZED` / `GAP_STATUS` / `TRANSPORT_LAG` / `APPLY_LAG`，**没有 SLA 时不硬编码延迟阈值，只报告当前状态 + 实际值**
- **综合证据链**：多指标联合证据识别风险趋势与需进一步分析的问题，输出异常项汇总、风险等级与建议进入的专项 Skill

---

## 二、适用场景

- 当前运行指标异常识别（是否处于异常状态、是否需要关注）
- 风险趋势发现（多指标联合证据提示潜在风险方向）
- 需进一步分析的问题分流（识别后导向专项深度诊断 Skill）

## 三、禁用场景 / 安全边界

- **严格只读**：仅做查询与异常识别，输出建议不执行变更
- 不执行 DDL / DML
- 不执行 `ALTER SYSTEM` / `ALTER DATABASE` / `ALTER SESSION`
- 不 KILL SESSION（不执行 `ALTER SYSTEM KILL SESSION` / `DISCONNECT SESSION`）
- 不执行 `COMMIT` / `ROLLBACK`
- 不执行 `BACKUP` / `RESTORE` / `RECOVER`
- 不执行 `SWITCHOVER` / `FAILOVER`
- 不修改任何数据库参数 / 内存参数 / redo 参数
- 不自动修复 / 自动调参 / 自动清理缓存 / 自动扩容
- **不执行 OS 命令**：不执行 `yasboot` / `systemctl` / `ps` / `top` / `df` / `du` 等
- 不硬编码 YashanDB 官方不存在的固定阈值
- 不把累计值当实时异常指标
- 不虚构 Buffer Hit Ratio
- 不将 `READ ONLY` 直接判为异常
- 不使用 sleep / 延时采样方法伪造速率
- 不调用其他 Skill、仅按需手动触发，单次执行耗时 ≤3s

---

## 四、异常判断原则

> **核心原则**：异常检测必须基于以下四类依据之一，**禁止自行设计 YashanDB 官方不存在的固定阈值**。

| 依据类别 | 说明 | 示例 |
|---------|------|------|
| **1. 官方明确状态** | 来自官方视图字段的明确状态值，可直接判定异常等级 | `V$DATABASE.STATUS=ABNORMAL` → 严重；`V$INSTANCE.STATUS` 非 `OPEN`（本应为 `OPEN`）→ 严重；主备 `CONNECTION=DISCONNECTED` / `STATUS=NEED REPAIR` / `GAP_STATUS=HAS GAP` → 异常 |
| **2. 用户提供阈值** | 用户在调用时明确提供的阈值 / SLA | 用户提供 `APPLY_LAG` SLA=30000ms，当前值超阈值 → 异常 |
| **3. 历史基线** | 用户提供或已有的历史基线用于对比 | 当前 `REDO_FLUSH_SPEED` 较历史基线明显升高 → 关注 |
| **4. 多指标联合证据** | 多个维度证据组合指向同一风险方向 | VM `CURR_SWAP_OUT` 非零 + 内存池 `FREE_SIZE` 低 + `POOL_EXTEND_TIMES` 频繁 → 关注 |

### 4.1 禁止硬编码固定阈值

**不得自行设计 YashanDB 官方不存在的固定阈值**，例如不得写：
- `CPU > 80%` 一定异常
- `Session > 500` 一定异常
- `Redo > 某值` 一定故障
- `TRANSPORT_LAG / APPLY_LAG > Xms` 一定异常（无 SLA 时）

### 4.2 无阈值时的输出要求

如果没有用户提供阈值 / 历史基线，对于无法直接依据官方明确状态判定的指标，应输出：

> "当前指标达到较高水平，是否异常需结合历史基线或业务容量确认。"

即：报告当前值 + 事实描述，不强行判异常。

### 4.3 异常等级定义

| 等级 | 含义 | 判定要求 | 示例 |
|------|------|---------|------|
| **正常** | 状态符合预期，无异常 | 官方明确状态为正常值 | `V$DATABASE.STATUS=NORMAL`、`V$INSTANCE.STATUS=OPEN` 且 `DATABASE_STATUS=ACTIVE`、主备 `CONNECTION=CONNECTED` 且 `STATUS=NORMAL` 且 `SYNCHRONIZED=YES` 且 `GAP_STATUS=NO GAP`（仅当配置主备时） |
| **关注** | 状态偏离预期或达较高水平，需结合上下文判断或持续观察 | 须说明依据（无阈值时只报告值，不强行判异常） | `READ ONLY`（需结合业务场景）、`USED_SIZE` 较高但 `FREE_SIZE` 仍充足、`POOL_EXTEND_TIMES` 非零、`SWAP_OUT_COUNT` 累计非零（需结合 `CURR_SWAP_OUT`）、备库 `TRANSPORT_LAG` / `APPLY_LAG` 非零但无 SLA（只报告实际值） |
| **异常** | 状态明显异常，需及时处理 | 官方明确异常状态或多指标联合证据 | `V$DATABASE.STATUS` 为 `NEED REPAIR` / `REDO MISMATCH`、主备 `CONNECTION=DISCONNECTED` 或 `STATUS=NEED REPAIR` 或 `GAP_STATUS=HAS GAP`、备库 `GAP_SEQ# != 0` |
| **严重** | 状态严重异常，可能影响业务连续性或数据安全 | 官方明确严重异常状态 | `V$DATABASE.STATUS=ABNORMAL`（数据库处于异常状态，不能执行写操作）、`V$INSTANCE.STATUS` 非 `OPEN`（如 `CLOSED` / `STARTED` / `MOUNTED` 且本应为 `OPEN`）、`V$INSTANCE.DATABASE_STATUS=INSTANCE RECOVERY` 长时间未恢复、主备 `NEED REPAIR` 且无可用备库 |

> **必须说明依据**：每个非"正常"等级的判定，必须说明来自四类依据的哪一类及具体证据。

### 4.4 "READ ONLY"特别说明

`V$DATABASE.OPEN_MODE=READ ONLY` **不能直接认为异常**：
- 备库正常状态可能为 `READ ONLY`
- 主库意外降级为 `READ ONLY` 才可能是异常
- 必须结合 `DATABASE_ROLE` 与业务场景判断，只报告事实，不强行判异常

---

## 五、累计值 vs 当前值 / 速率区分原则（重要准确性约束）

> 本 Skill 的核心准确性要求：必须严格区分**累计统计**、**当前瞬时状态**、**近期速率**三类字段，**不把累计值当实时异常指标**。

| 视图 | 累计统计字段（不可当实时异常） | 当前状态 / 近期速率字段（可直接参考） |
|------|------------------------------|--------------------------------------|
| `V$SYSTEM_EVENT` | `TOTAL_WAITS` / `TIME_WAITED`（实例启动以来累计，单位毫秒） | `AVERAGE_WAIT`（平均，非累计） |
| `V$SYSTEM_WAIT_CLASS` | `TOTAL_WAITS` / `TIME_WAITED`（累计，单位**微秒**，与 `V$SYSTEM_EVENT` 单位不同不可混用） | - |
| `V$REDOSTAT` | `TOTAL_WRITE_SIZE`（启动以来累计，字节） | `REDO_FLUSH_SPEED`（近 3 秒 KB/s）/ `CHECKPOINT_SPEED`（近 3 秒 KB/s）/ `AVR_CHECKPOINT_SPEED`（近 3000 秒 KB/s）/ `FREE_SPACE_SIZE`（当前剩余，字节） |
| `V$VMSTAT` | `ALLOC_COUNT` / `OPEN_COUNT` / `CLOSE_COUNT` / `FREE_COUNT` / `SWAP_OUT_COUNT` / `SWAP_IN_COUNT` / `IO_WAIT_COUNT` / `EXTEND_COUNT`（累计） | `CURR_OPEN` / `CURR_CLOSE` / `CURR_SWAP_OUT`（当前） |
| `V$GLOBAL_MPOOL` | `POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES`（累计次数） | `TOTAL_SIZE` / `USED_SIZE` / `FREE_SIZE`（当前快照） |

**关键约束**：
- 不得仅凭累计值大小说"当前异常"。例如不得写：`TOTAL_WRITE_SIZE` 大 → 当前 redo 异常；`SWAP_OUT_COUNT` 大 → 当前 swap 异常。
- 累计统计只能描述累计状态、排名和相对占比。
- `V$SYSTEM_EVENT` / `V$SYSTEM_WAIT_CLASS` 为累计统计，**不是当前瞬时等待**，判断当前等待优先用 `V$SESSION.WAIT_EVENT` / `WAIT_CLASS`。
- `V$REDOSTAT` 的速率字段（`REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED`）本身为官方定义的近期速率字段，可直接展示但需标注窗口长度，不得与 `TOTAL_WRITE_SIZE` 累计值混淆。
- 如需速率变化但当前 Skill 没有可靠时间窗口输入，应提示需要监控类 Skill 或已有监控数据，**不使用 sleep / 延时采样方法伪造速率**。

---

## 六、V$ / GV$ / DV$ 作用域（依据 YashanDB 官方定义）

严格依据 YashanDB 官方动态视图语义区分：

| 前缀 | 作用域（官方语义） | 适用说明 |
|------|------------------|---------|
| `V$` | 当前所在实例节点数据，**所有部署形态一致** | 单机部署 / 共享集群单节点查看 / 分布式节点本节点查看 |
| `GV$` | 详见下表（按部署形态不同语义有别） | 单机等同 `V$`；共享集群汇聚所有实例；分布式 CN 节点汇聚所有节点、其他节点等同 `V$` |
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

## 七、不同部署模式下的实例标识规则（非"部署模式判断"）

> **重要**：以下为"不同部署模式下的实例标识规则"，**不是"部署模式判断"**。`INSTANCE_NUMBER = 1` 本身**不能证明数据库一定是单机部署**。部署模式应来自明确的环境 / 拓扑 / 平台连接信息；在已知部署模式后，再根据官方规则选择 `INSTANCE_NUMBER` 或 `GROUP_ID` / `GROUP_NODE_ID` 作为实例标识。**不得仅凭 `INSTANCE_NUMBER` 反推出产品部署形态**。

| 部署模式 | 实例标识规则（已知部署模式后适用） |
|---------|--------------------------------|
| 单机部署 | `INSTANCE_NUMBER = 1`（仅在已知单机部署后使用，不作为反推部署模式的依据） |
| 共享集群部署 | `INSTANCE_NUMBER` 取自 `GV$INSTANCE.INSTANCE_NUMBER`，并以 `INST_ID` 区分不同实例 |
| 分布式集群部署 | `INSTANCE_NUMBER` 取自 `GV$INSTANCE.INSTANCE_NUMBER` |
| 存算一体分布式集群部署 | `INSTANCE_NUMBER` 取自 `GV$INSTANCE.GROUP_ID` 与 `GROUP_NODE_ID` 拼接，格式如 `'3-1'` |

> 部署模式判断依据来源：官方文档 - DBMS_AWR.AWR_REPORT 参数说明。本 Skill 在使用 `INSTANCE_NUMBER` 等字段前，应优先从环境信息获取部署模式，不假设、不反推。

---

## 八、数据来源与异常检测维度

> 所有视图、字段、状态值与单位均依据 YashanDB 官方文档确认，未套用 Oracle / MySQL，未杜撰。

### 8.1 数据库状态（始终作为基线检测，不论 anomaly_scope）

| 视图 | 关键官方字段 | 异常识别要点 |
|------|------------|------------|
| `V$DATABASE` | `DATABASE_NAME` / `DATABASE_ROLE`（PRIMARY/STANDBY/LOGICAL STANDBY/CASCADE STANDBY）/ `LOG_MODE` / `OPEN_MODE`（READ_ONLY/READ_WRITE/MOUNTED）/ `STATUS`（NORMAL/NEED REPAIR/REDO MISMATCH/ABNORMAL）/ `PROTECTION_MODE` / `SWITCHOVER_STATUS` / `CURRENT_SCN` | `STATUS=ABNORMAL` → 严重；`NEED REPAIR` / `REDO MISMATCH` → 异常；`OPEN_MODE=READ ONLY` 不直接判异常（需结合 `DATABASE_ROLE` 与业务场景） |
| `V$INSTANCE` | `STATUS`（CLOSED/STARTED/MOUNTED/OPEN/OPEN UPGRADE）/ `VERSION` / `STARTUP_TIME` / `HOST_NAME` / `INSTANCE_NUMBER` / `INSTANCE_NAME` / `INSTANCE_ROLE`（MASTER_ROLE/NORMAL_ROLE）/ `DATABASE_STATUS`（ACTIVE/INSTANCE RECOVERY） | `STATUS` 非 `OPEN`（本应为 `OPEN`）→ 严重；`DATABASE_STATUS=INSTANCE RECOVERY` 长时间未恢复 → 严重 |
| `GV$INSTANCE` | `INST_ID` / `GROUP_ID` / `GROUP_NODE_ID` / `STATUS` / `VERSION` / `STARTUP_TIME` / `HOST_NAME` / `INSTANCE_NUMBER` / `INSTANCE_NAME` / `INSTANCE_ROLE` | 集群范围多节点状态比对，按节点分别展示，**不得把不同 `INST_ID` 数据直接相加** |

### 8.2 会话异常（anomaly_scope: all / session）

| 视图 | 关键官方字段 | 异常识别要点 |
|------|------------|------------|
| `V$SESSION` | `SID` / `SERIAL#` / `USERNAME` / `STATUS`（ACTIVE/INACTIVE/KILLED）/ `SQL_ID` / `PREV_SQL_ID` / `WAIT_EVENT` / `WAIT_CLASS` / `EXEC_START_TIME` / `LAST_CALL_ET` / `PROGRAM` / `OSUSER` / `MACHINE` / `IP_ADDRESS` / `TYPE`（USER/BACKGROUND）/ `LOGON_TIME` | 统计 `ACTIVE` / `KILLED` 数量；`KILLED` 残留会话 → 关注；异常长时间 `ACTIVE` 候选（按 `EXEC_START_TIME` 排序）→ 关注；**不仅凭 `ACTIVE` 数量判定性能异常** |

> **`LAST_CALL_ET` 语义（沿用已完成 Skill 的正确语义）**：
> - 在 YashanDB 23.4.14+ 中，`V$SESSION.LAST_CALL_ET` 表示"会话最近一次调用的执行时间"（单位：秒）。若 `STATUS = 'ACTIVE'`，该值表示会话变为活跃状态以来经过的时间；若 `STATUS = 'INACTIVE'`，表示会话变为非活跃状态以来经过的时间。
> - **它不能无条件等同于"当前 SQL 已执行多久"**：会话进入活跃状态后可能执行多条 SQL，或等待资源、或处于网络交互。
> - 因此本 Skill：**不输出**"`LAST_CALL_ET=120s`，所以当前 SQL 已运行 120 秒"这种确定性结论；**优先展示 `EXEC_START_TIME`**（当前 SQL 开始执行时间，TIMESTAMP 类型）；`LAST_CALL_ET` 仅作会话活跃持续时间辅助指标。
> - 版本 < 23.4.14 时字段可能不存在，回退使用 `EXEC_START_TIME` 进行辅助判断，不使用未经确认的时间计算语法。

### 8.3 等待异常（anomaly_scope: all / wait）

| 视图 | 关键官方字段 | 异常识别要点 |
|------|------------|------------|
| `V$SESSION` | `WAIT_EVENT` / `WAIT_CLASS`（当前等待，瞬时） | 当前 `ACTIVE` 会话的等待事件与类别，反映当前瞬时等待 |
| `V$SYSTEM_EVENT` | `EVENT` / `WAIT_CLASS` / `TOTAL_WAITS` / `TIME_WAITED`（毫秒）/ `AVERAGE_WAIT`（毫秒） | **累计统计**，非当前瞬时等待；用于累计等待排名与相对占比 |
| `V$SYSTEM_WAIT_CLASS` | `WAIT_CLASS_ID` / `WAIT_CLASS#` / `WAIT_CLASS` / `TOTAL_WAITS` / `TIME_WAITED`（**微秒**）/ `TOTAL_WAITS_FG` / `TIME_WAITED_FG` | **累计统计**，非当前瞬时等待；`TIME_WAITED` 单位为微秒，与 `V$SYSTEM_EVENT`（毫秒）不同，**不可直接混用数值比较** |

> **关键约束**：
> - 判断"当前等待异常"优先用 `V$SESSION.WAIT_EVENT` / `WAIT_CLASS`（瞬时）。
> - `V$SYSTEM_EVENT` / `V$SYSTEM_WAIT_CLASS` 为累计统计，不能冒充当前瞬时速率，仅用于累计等待排名与相对占比分析。
> - 跨视图排序/比较必须先做单位换算（1 毫秒 = 1000 微秒）。

### 8.4 Redo 异常（anomaly_scope: all / redo）

| 视图 | 关键官方字段 | 字段语义与单位 | 异常识别要点 |
|------|------------|--------------|------------|
| `V$REDOSTAT` | `REDO_FLUSH_SPEED` | 最近 3 秒平均 redo 刷盘速度，**KB/s**（近期速率字段，非累计） | 结合历史基线判断是否明显变化；无基线时报告值 |
| | `CHECKPOINT_SPEED` | 最近 3 秒平均 checkpoint 推进速度，**KB/s**（近期速率字段，非累计） | 结合历史基线判断是否异常活跃；无基线时报告值 |
| | `AVR_CHECKPOINT_SPEED` | 最近 3000 秒平均速度，**KB/s**（长窗口速率字段，非累计） | 与 `CHECKPOINT_SPEED` 对比判断短期是否偏离长期均值 |
| | `FREE_SPACE_SIZE` | redo 剩余空间，**字节**（当前状态字段） | 明显不足 → 关注/异常（须说明依据，无基线只报告值） |
| | `TOTAL_WRITE_SIZE` | 数据库启动以来 redo 写入总大小，**字节**（启动以来累计值） | **累计值，不可当异常速度**，仅用于累计状态描述 |
| | `BATCH_COMMIT_DELAY` | 当 `COMMIT_LOGGING=BATCH` 时，事务提交到触发 redo 刷盘的延迟，**微秒（us）** | 结合业务判断 |

> **关键约束**：严格区分速率字段（`REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED`）与累计字段（`TOTAL_WRITE_SIZE`），**不得把累计值当异常速度**。

### 8.5 内存异常（anomaly_scope: all / memory）

| 视图 | 关键官方字段 | 异常识别要点 |
|------|------------|------------|
| `V$GLOBAL_MPOOL` | `NAME` / `TOTAL_SIZE` / `USED_SIZE` / `FREE_SIZE` / `POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES` | `FREE_SIZE` 明显不足 → 关注/异常；`POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES` 非零 → 存在扩展/回收迹象（累计次数，需结合 `CURR` 判断当前是否活跃）；**不仅凭 `USED_SIZE` 高判断异常** |

> **关键约束**：`POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES` 为累计次数，反映历史曾发生扩展/回收，不直接等同于当前正在频繁扩展/回收。判断当前是否接近耗尽以 `FREE_SIZE` 当前快照为主。

### 8.6 VM 异常（anomaly_scope: all / vm）

| 视图 | 关键官方字段 | 字段性质 | 异常识别要点 |
|------|------------|---------|------------|
| `V$VMSTAT` | `SID` / `ALLOC_COUNT` / `OPEN_COUNT` / `CLOSE_COUNT` / `FREE_COUNT` / `SWAP_OUT_COUNT` / `SWAP_IN_COUNT` / `IO_WAIT_COUNT` / `EXTEND_COUNT` | 累计统计（`*_COUNT`） | **不可当当前 swap 速度**；累计非零只反映历史曾发生 |
| | `CURR_OPEN` / `CURR_CLOSE` / `CURR_SWAP_OUT` | 当前状态（`CURR_*`） | `CURR_SWAP_OUT` 非零 → 当前存在换出 → 关注 |

> **关键约束**：区分累计统计（`*_COUNT`）与当前状态（`CURR_*`），**不将累计 swap 次数直接解释为当前 swap 速度**。`CURR_SWAP_OUT` 非零是当前 VM 压力的直接证据。

### 8.7 Buffer Pool 异常（anomaly_scope: all / buffer）

| 视图 | 关键官方字段 | 异常识别要点 |
|------|------------|------------|
| `V$BUFFER_POOL_STATISTICS` | `ID` / `SIZE` / `NUM_TOTAL` / `NUM_RESIDENT` / `NUM_MAIN` / `NUM_AUXILLIARY` / `NUM_WRITE` / `NUM_TEMP` | 仅依据官方字段判断；**不得虚构 Buffer Hit Ratio 字段**（该视图无此字段） |

> **关键约束**：`V$BUFFER_POOL_STATISTICS` 本身**无 Buffer Hit % 字段**。如果引用 Buffer Hit，必须明确它来自其他已确认统计来源（如 `V$SYSSTAT` 中相关统计项按 `NAME` 匹配），**不得写成好像由 `V$BUFFER_POOL_STATISTICS` 直接返回命中率**。

### 8.8 HA 异常（anomaly_scope: all / ha，仅当环境存在主备关系时）

> **沿用 inspect 已确认逻辑**：先通过 `V$DATABASE.DATABASE_ROLE` 与环境 / 拓扑信息确认当前节点角色，再按角色选择视图。

| 节点角色 | 视图 | 关键官方字段 | 异常识别要点 |
|---------|------|------------|------------|
| 主库侧（`DATABASE_ROLE=PRIMARY` 且配置下游备库） | `V$ARCHIVE_DEST_STATUS` / `GV$ARCHIVE_DEST_STATUS` | `DEST_ID` / `DEST_NAME` / `CONNECTION`（CONNECTED/DISCONNECTED）/ `STATUS`（NORMAL/PENDING/NEED REPAIR/UNKNOWN）/ `DATABASE_MODE` / `RECEIVED_SEQ#` / `APPLIED_SEQ#` / `SYNCHRONIZED`（YES/NO）/ `GAP_STATUS`（NO GAP/HAS GAP）/ `DB_UNIQUE_NAME` / `DISCONNECT_TIME` | `CONNECTION=DISCONNECTED` 或 `STATUS=NEED REPAIR` 或 `GAP_STATUS=HAS GAP` → 异常 |
| 备库侧（`DATABASE_ROLE=STANDBY` / `LOGICAL STANDBY`） | `V$REPLICATION_STATUS` / `GV$REPLICATION_STATUS` | `THREAD#` / `CONNECTION` / `STATUS` / `PEER_ROLE` / `PEER_MODE` / `PEER_ADDR` / `PEER_POINT` / `PEER_LFN` / `RECEIVED_POINT` / `RECEIVED_LFN` / `APPLIED_POINT` / `APPLIED_LFN` / `TRANSPORT_LAG`（毫秒）/ `APPLY_LAG`（毫秒）/ `APPLY_FINISH_TIME` / `GAP_SEQ#`（0=无 GAP）/ `ERROR` / `TIME_SINCE_LAST_MSG`（秒） | `CONNECTION=DISCONNECTED` 或 `STATUS=NEED REPAIR` 或 `GAP_SEQ# != 0` → 异常 |

> **`TRANSPORT_LAG` / `APPLY_LAG` 阈值**：只报告实际值及相对情况，**没有组织 SLA 或明确基线时不得硬编码"超过 X ms 就是异常"**。
>
> **"无记录"特别说明**：
> - `V$ARCHIVE_DEST_STATUS` 无记录：当前节点为主库且未配置下游备库；或当前节点为没有下游级联备的普通备库。需结合 `DATABASE_ROLE` 与环境 / 拓扑关系解释，**不直接判异常**。
> - `V$REPLICATION_STATUS` 无记录：当前节点为主库（主库侧没有备库侧记录）。**不能直接判数据库异常**。

---

## 九、异常检测查询参考（只读）

> 本 Skill 依据 YashanDB 官方文档直接使用官方确认字段编写只读 `SELECT`，**不依赖 `DESC` 命令前置确认字段**（`DESC` 属于客户端表结构查看能力，不能假设平台数据库驱动 / Agent 执行器一定支持）。如某小版本字段确有差异，查询失败时按异常处理回退：明确版本条件或回退到更小的、官方确认稳定的字段集合，不杜撰不存在的字段。

### 9.1 数据库状态（基线，始终检测）

```sql
-- 数据库信息（DATABASE_ROLE 非 ROLE，值为 PRIMARY/STANDBY/LOGICAL STANDBY/CASCADE STANDBY）
SELECT DATABASE_ID, DATABASE_NAME, DATABASE_ROLE, LOG_MODE, OPEN_MODE, STATUS,
       PROTECTION_MODE, SWITCHOVER_STATUS, CURRENT_SCN
FROM   V$DATABASE;
```

```sql
-- 实例信息（依据官方 V$INSTANCE 字段，本节点视图）
SELECT STATUS,
       VERSION,
       STARTUP_TIME,
       HOST_NAME,
       INSTANCE_NUMBER,
       INSTANCE_NAME,
       INSTANCE_ROLE,
       DATABASE_STATUS
FROM   V$INSTANCE;
```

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
       INSTANCE_ROLE
FROM   GV$INSTANCE
ORDER BY INST_ID;
```

### 9.2 会话异常（anomaly_scope: all / session）

```sql
-- 会话状态汇总（按 STATUS / TYPE 汇总）
SELECT STATUS,
       TYPE,
       COUNT(*) AS SESSION_CNT
FROM   V$SESSION
GROUP BY STATUS, TYPE
ORDER BY STATUS, TYPE;
```

```sql
-- KILLED 残留会话（关注项）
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

```sql
-- 异常长时间 ACTIVE 会话候选（版本 >= 23.4.14，LAST_CALL_ET 仅作会话活跃持续时间辅助，不冒充 SQL 执行时长）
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
       IP_ADDRESS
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
       IP_ADDRESS
FROM   V$SESSION
WHERE  STATUS = 'ACTIVE'
  AND  TYPE = 'USER'
ORDER BY EXEC_START_TIME ASC
FETCH FIRST :top_n ROWS ONLY;
```

### 9.3 等待异常（anomaly_scope: all / wait）

```sql
-- 当前 ACTIVE 会话的瞬时等待（V$SESSION.WAIT_EVENT / WAIT_CLASS，当前等待，非累计）
SELECT SID,
       SERIAL#,
       USERNAME,
       STATUS,
       SQL_ID,
       WAIT_EVENT,
       WAIT_CLASS,
       EXEC_START_TIME
FROM   V$SESSION
WHERE  STATUS = 'ACTIVE'
  AND  TYPE = 'USER'
ORDER BY EXEC_START_TIME ASC;
```

```sql
-- 系统级累计等待事件 TOP N（V$SYSTEM_EVENT，TIME_WAITED 单位：毫秒，实例启动以来累计，非当前瞬时速率）
SELECT EVENT,
       WAIT_CLASS,
       TOTAL_WAITS,
       TIME_WAITED,
       AVERAGE_WAIT
FROM   V$SYSTEM_EVENT
ORDER BY TIME_WAITED DESC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 系统级等待类别汇总（V$SYSTEM_WAIT_CLASS，TIME_WAITED 单位：微秒，与 V$SYSTEM_EVENT 不同）
-- 换算为毫秒后展示，避免单位混淆
SELECT WAIT_CLASS_ID,
       WAIT_CLASS#,
       WAIT_CLASS,
       TOTAL_WAITS,
       TIME_WAITED AS TIME_WAITED_US,
       ROUND(TIME_WAITED / 1000.0, 3) AS TIME_WAITED_MS,
       TOTAL_WAITS_FG,
       TIME_WAITED_FG AS TIME_WAITED_FG_US
FROM   V$SYSTEM_WAIT_CLASS
ORDER BY TIME_WAITED DESC;
```

> **分布式集群部署**：可使用对应的 `DV$` 前缀视图查看所有节点信息，字段含义与 `V$` 视图一致。**不得把不同节点的累计值直接相加后称为"集群总等待"**，应按节点分别展示。

### 9.4 Redo 异常（anomaly_scope: all / redo）

```sql
-- Redo / Checkpoint 统计查询（官方字段，单位见 8.4 说明）
-- 严格区分速率字段与累计字段
SELECT REDO_FLUSH_SPEED,
       CHECKPOINT_SPEED,
       AVR_CHECKPOINT_SPEED,
       FREE_SPACE_SIZE,
       TOTAL_WRITE_SIZE,
       BATCH_COMMIT_DELAY
FROM   V$REDOSTAT;
```

> **诊断原则**：不把单一 redo 指标直接等同于磁盘瓶颈。Redo 异常需结合 `FREE_SPACE_SIZE` 剩余空间、速率字段（`REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED`）与历史基线综合判断。

### 9.5 内存异常（anomaly_scope: all / memory）

```sql
-- 全局内存池统计查询（官方字段）
SELECT NAME,
       TOTAL_SIZE,
       USED_SIZE,
       FREE_SIZE,
       POOL_EXTEND_TIMES,
       POOL_RECYCLE_TIMES
FROM   V$GLOBAL_MPOOL
ORDER BY USED_SIZE DESC;
```

### 9.6 VM 异常（anomaly_scope: all / vm）

```sql
-- VM Pool 统计查询（官方字段，区分累计值 *_COUNT 与当前值 CURR_*）
SELECT SID,
       ALLOC_COUNT,
       OPEN_COUNT,
       CLOSE_COUNT,
       FREE_COUNT,
       SWAP_OUT_COUNT,
       SWAP_IN_COUNT,
       IO_WAIT_COUNT,
       EXTEND_COUNT,
       CURR_OPEN,
       CURR_CLOSE,
       CURR_SWAP_OUT
FROM   V$VMSTAT
ORDER BY SWAP_OUT_COUNT DESC
FETCH FIRST :top_n ROWS ONLY;
```

### 9.7 Buffer Pool 异常（anomaly_scope: all / buffer）

```sql
-- Buffer Pool 统计查询（官方字段，无 Buffer Hit % 字段）
SELECT ID,
       SIZE,
       NUM_TOTAL,
       NUM_RESIDENT,
       NUM_MAIN,
       NUM_AUXILLIARY,
       NUM_WRITE,
       NUM_TEMP
FROM   V$BUFFER_POOL_STATISTICS
ORDER BY ID;
```

### 9.8 HA 异常（anomaly_scope: all / ha，仅当环境存在主备关系时）

```sql
-- 第一步：确认当前节点角色
SELECT DATABASE_ROLE, OPEN_MODE, STATUS FROM V$DATABASE;
```

```sql
-- 第二步（主库侧，DATABASE_ROLE=PRIMARY 且配置下游备库）：
-- 检查下游备库状态
SELECT DEST_ID,
       DEST_NAME,
       CONNECTION,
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
-- 第三步（备库侧，DATABASE_ROLE=STANDBY / LOGICAL STANDBY）：
-- 检查与上游主库的 redo 传输 / 回放状态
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
FROM   V$REPLICATION_STATUS;
```

---

## 十、综合证据链与异常判定

> **异常判定原则**：禁止单指标直接定根因。统一采用：事实证据 → 多维度关联 → 异常等级判定 → 待确认项 → 建议进入的专项 Skill。

### 10.1 常见误判警示

| 单一指标 | 不直接等同于 | 需结合的其他证据 |
|---------|------------|----------------|
| `ACTIVE` 会话数量多 | 一定性能异常 | 等待事件类别、`EXEC_START_TIME`、SQL 负载、历史基线 |
| `USED_SIZE` 高 | 一定内存不足 | `FREE_SIZE`、`POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES`、VM `CURR_SWAP_OUT` |
| `SWAP_OUT_COUNT` 大 | 当前 swap 异常 | `CURR_SWAP_OUT`（当前状态）、历史基线 |
| `TOTAL_WRITE_SIZE` 大 | 当前 redo 异常 | `REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `FREE_SPACE_SIZE`（速率与当前状态） |
| `V$SYSTEM_EVENT.TIME_WAITED` 大 | 当前等待异常 | `V$SESSION.WAIT_EVENT`（当前瞬时等待）、历史基线 |
| `READ ONLY` | 一定异常 | `DATABASE_ROLE`、业务场景 |
| `TRANSPORT_LAG` / `APPLY_LAG` 非零 | 一定异常 | 组织 SLA、历史基线、`CONNECTION` / `STATUS` / `GAP_SEQ#` |

### 10.2 多指标联合证据风险方向

| 风险方向 | 需组合的证据维度 | 异常等级（依据证据强度） | 建议进入 |
|---------|---------------|----------------------|---------|
| 数据库状态明确异常 | `V$DATABASE.STATUS` 为 `NEED REPAIR` / `REDO MISMATCH` / `ABNORMAL` | 异常 / 严重 | `db-yashandb-diagnose-perf`（综合性能诊断） |
| 主备同步中断 | 主库侧 `CONNECTION=DISCONNECTED` / `STATUS=NEED REPAIR` / `GAP_STATUS=HAS GAP`，或备库侧 `CONNECTION=DISCONNECTED` / `STATUS=NEED REPAIR` / `GAP_SEQ# != 0` | 异常 | `db-yashandb-inspect`（HA 状态巡检） |
| Redo 空间明显不足 | `FREE_SPACE_SIZE` 明显不足（须说明依据）+ 速率字段明显变化（须结合基线） | 关注 / 异常 | `db-yashandb-diagnose-perf` |
| VM 当前存在换出 | `CURR_SWAP_OUT` 非零 + 内存池 `FREE_SIZE` 低 + `POOL_EXTEND_TIMES` 非零 | 关注 | `db-yashandb-diagnose-perf` |
| 等待异常（行锁 / 死锁线索） | 当前 `ACTIVE` 会话 `WAIT_CLASS` 为 `APPLICATION` / `CONCURRENCY`，等待行锁事件 | 关注 | `db-yashandb-diagnose-deadlock`（死锁 trace 解析） |
| 等待异常（I/O 方向） | 当前 `ACTIVE` 会话 `WAIT_CLASS` 为 `USER I/O` + 累计 `USER I/O` 等待占比偏高 | 关注 | `db-yashandb-diagnose-perf` / `db-yashandb-diagnose-slow-query` |
| 异常长时间活跃会话 | `EXEC_START_TIME` 较早的 `ACTIVE` 会话 + 等待事件 | 关注 | `db-yashandb-diagnose-perf` / `db-yashandb-diagnose-slow-query` |

---

## 十一、与其他 Skill 的职责边界

| Skill | 职责 | 与本 Skill 的区分 |
|-------|------|------------------|
| `db-yashandb-monitor-realtime` | 获取当前指标当前值（CPU / Session / Redo / Memory 当前值） | monitor-realtime 负责"采集当前值"；**本 Skill 负责"根据已有指标判断是否存在异常 / 是否需要关注 / 是否建议进入专项分析"** |
| `db-yashandb-diagnose-perf` | 进一步分析根因（综合性能体检 + 瓶颈方向定位） | diagnose-perf 负责根因深度诊断；**本 Skill 不生成复杂性能分析报告，不替代 diagnose-perf** |
| `db-yashandb-diagnose-slow-query` | 慢 SQL 深度诊断（执行计划 / AUTOTRACE / 根因） | 本 Skill 只识别"需进入慢 SQL 分析"的方向，不查 `V$SQL_PLAN` / 不 `EXPLAIN` |
| `db-yashandb-diagnose-awr` | AWR 历史区间分析 | 本 Skill 不分析历史区间，只识别"需进入 AWR 分析"的方向 |
| `db-yashandb-diagnose-deadlock` | 死锁 trace 解析 / 等待环重建 | 本 Skill 只识别死锁线索，不解析 trace |
| `db-yashandb-inspect` | 日常只读健康巡检（状态 / 空间 / 无效对象 / 归档 / 主备 / 备份 / 会话） | inspect 为日常巡检；本 Skill 聚焦"实时运行指标异常识别" |

**本 Skill 特别禁止**：
- 实时指标采集（不替代 `monitor-realtime` 的采集职责）
- 综合性能诊断（不分析等待事件根因 / SQL 执行计划 / 不生成复杂性能分析报告）
- 慢 SQL 分析（不查 `V$SQL_PLAN` / 不 `EXPLAIN` / 不解读 AUTOTRACE）
- AWR 历史分析（不调用 `DBMS_AWR.AWR_REPORT`、不分析快照区间差值）
- 死锁 trace 解析（不解析 Deadlock graph / 不重建等待环）
- 自动修复 / 自动调参 / 自动清理缓存 / 自动扩容

---

## 十二、表达方式（事实 / 推断 / 待确认）

所有结论统一采用"事实证据 → 推断 → 待确认项 → 处理建议"的表达方式：

- **事实**：直接来自官方视图字段的当前状态（如 `V$DATABASE.STATUS = 'ABNORMAL'`、`V$ARCHIVE_DEST_STATUS.CONNECTION = 'DISCONNECTED'`、`V$VMSTAT.CURR_SWAP_OUT` 非零、`V$REDOSTAT.FREE_SPACE_SIZE` 当前值）
- **推断**：基于事实与多指标联合证据的逻辑推导（如"VM 当前存在换出 + 内存池 FREE_SIZE 低，可能存在内存压力"），需明确标注为推断并说明依据类别
- **待确认**：需要其他信息源或具备权限的运维确认的事项（如"需结合历史基线确认是否明显偏离"、"需结合组织 SLA 判定延迟是否异常"、"需结合业务场景确认 READ ONLY 是否为预期状态"）
- **处理建议**：仅作为参考建议，本 Skill **不执行任何变更操作**

---

## 十三、输出结构

```
========================================
YashanDB 实时运行指标异常检测报告
========================================

【检测时间】YYYY-MM-DD HH:MM:SS
【实例地址】<instance_host>
【检测范围】<anomaly_scope>
【部署模式】<来源：环境 / 拓扑信息，非 INSTANCE_NUMBER 反推>

----------------------------------------
一、总体状态
----------------------------------------
【总体状态】正常 / 关注 / 异常 / 严重
【异常项数量】严重 X 项 / 异常 Y 项 / 关注 Z 项

----------------------------------------
二、异常项汇总
----------------------------------------
| 指标 | 当前值 | 判断 | 依据 | 风险等级 |
|------|--------|------|------|---------|
（仅列非"正常"项，按风险等级严重→关注排序）

----------------------------------------
三、各指标分析
----------------------------------------
1. 数据库状态（事实）
   - V$DATABASE.STATUS: <值>  → <判断>
   - V$INSTANCE.STATUS: <值>  → <判断>
   - V$INSTANCE.DATABASE_STATUS: <值>  → <判断>
   （READ ONLY 须结合 DATABASE_ROLE 与业务场景，不直接判异常）

2. Session（事实 + 推断）
   - USER 会话：<总数>（ACTIVE: <n>, INACTIVE: <n>, KILLED: <n>）
   - KILLED 残留会话 <n> 个：SID=...  → <判断>
   - 异常长时间 ACTIVE 候选（TOP <top_n>，按 EXEC_START_TIME 排序）：
     SID=..., SQL_ID=..., EXEC_START_TIME=..., WAIT_EVENT=...  → <判断>
   （EXEC_START_TIME 表示当前 SQL 开始执行时间；LAST_CALL_ET 仅作会话活跃持续时间辅助，不冒充 SQL 精确执行时长）
   （不仅凭 ACTIVE 数量判定性能异常）

3. Wait（事实 + 推断）
   - 当前 ACTIVE 会话瞬时等待（V$SESSION.WAIT_EVENT / WAIT_CLASS）：...
   - 系统级累计等待 TOP（V$SYSTEM_EVENT，TIME_WAITED 单位毫秒，累计非瞬时）：...
   - 系统级等待类别汇总（V$SYSTEM_WAIT_CLASS，TIME_WAITED 单位微秒，与 V$SYSTEM_EVENT 不同）：...
   （SYSTEM_EVENT / SYSTEM_WAIT_CLASS 为累计统计，非当前瞬时等待）

4. Redo（事实 + 推断）
   - REDO_FLUSH_SPEED（近3秒 KB/s）: <值>
   - CHECKPOINT_SPEED（近3秒 KB/s）: <值>
   - AVR_CHECKPOINT_SPEED（近3000秒 KB/s）: <值>
   - FREE_SPACE_SIZE（字节）: <值>
   - TOTAL_WRITE_SIZE（字节，启动以来累计，不可当异常速度）: <值>
   （速率字段与累计字段语义不同，不得混淆）

5. Memory（事实 + 推断）
   - V$GLOBAL_MPOOL: NAME=..., TOTAL_SIZE=..., USED_SIZE=..., FREE_SIZE=..., POOL_EXTEND_TIMES=..., POOL_RECYCLE_TIMES=...
   （不仅凭 USED_SIZE 高判断异常；POOL_EXTEND_TIMES / POOL_RECYCLE_TIMES 为累计次数）

6. VM（事实 + 推断）
   - V$VMSTAT: SWAP_OUT_COUNT（累计）=..., CURR_SWAP_OUT（当前）=...
   （区分累计 *_COUNT 与当前 CURR_*，不将累计 swap 次数直接解释为当前 swap 速度）

7. Buffer（事实）
   - V$BUFFER_POOL_STATISTICS: ID=..., NUM_TOTAL=..., NUM_RESIDENT=..., NUM_WRITE=...
   （该视图无 Buffer Hit % 字段，不虚构）

8. HA（事实 + 推断，仅当环境存在主备关系时）
   - DATABASE_ROLE=<角色>
   - 主库侧 V$ARCHIVE_DEST_STATUS: CONNECTION=..., STATUS=..., SYNCHRONIZED=..., GAP_STATUS=...
   - 备库侧 V$REPLICATION_STATUS: CONNECTION=..., STATUS=..., TRANSPORT_LAG=..., APPLY_LAG=..., GAP_SEQ#=...
   （没有 SLA 时不硬编码延迟阈值，只报告当前状态 + 实际值）

----------------------------------------
四、建议进入专项 Skill
----------------------------------------
- 性能问题（根因深度诊断）→ db-yashandb-diagnose-perf
- 慢 SQL → db-yashandb-diagnose-slow-query
- 历史问题（AWR 区间分析）→ db-yashandb-diagnose-awr
- 死锁（trace 解析）→ db-yashandb-diagnose-deadlock
- HA 状态巡检 → db-yashandb-inspect

----------------------------------------
五、无法确认事项
----------------------------------------
- 缺少历史基线时：部分指标（速率、等待累计、内存占用等）无法判断是否明显偏离
- 缺少组织 SLA 时：TRANSPORT_LAG / APPLY_LAG 无法判定是否异常
- 缺少业务容量时：ACTIVE 会话数量 / 内存占用等无法判定是否超容量
（明确说明：以上情形只报告当前值，不强行判异常）

========================================
本检测为严格只读（safe_level: query），未执行任何变更操作。
========================================
```

---

## 十四、异常处理

- **部署模式不支持某视图**：依据官方文档确认视图在当前部署模式下的可用性，不支持时明确提示并跳过该维度，不假设一定可用。
- **视图 / 字段不存在**：本 Skill 依据 YashanDB 官方文档固定使用官方确认字段，**不在执行流程中依赖 `DESC` 命令前置确认**。如某个小版本字段确有差异，查询失败时按异常处理回退：明确版本条件或回退到更小的、官方确认稳定的字段集合，不杜撰不存在的字段。
- **`V$SESSION.LAST_CALL_ET` 字段不存在**（版本 < 23.4.14）：回退使用 `EXEC_START_TIME`（TIMESTAMP 类型）进行辅助判断，不使用未经确认的计算语法。`LAST_CALL_ET` 仅作会话活跃持续时间辅助指标，不冒充当前 SQL 精确执行时长。
- **累计值无法直接转换为速率**：如需速率分析（QPS / TPS / 每秒等待），提示用户使用监控类 Skill 或 AWR 区间分析（`db-yashandb-diagnose-awr`），不在本 Skill 中使用 sleep / 延时采样方法伪造速率。`V$REDOSTAT` 的 `REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED` 本身为官方定义的速率字段，可直接展示但需标注窗口长度，不与累计值混淆。
- **单位混淆**：`V$SYSTEM_EVENT.TIME_WAITED` 为毫秒，`V$SYSTEM_WAIT_CLASS.TIME_WAITED` 为微秒，跨视图比较必须先换算，异常情况下若单位不确定则放弃跨视图比较，只单独展示。
- **HA "无记录"**：`V$ARCHIVE_DEST_STATUS` / `V$REPLICATION_STATUS` 无记录需结合 `DATABASE_ROLE` 与环境 / 拓扑关系解释，不直接判异常。
- **单条查询失败不影响整体**：标记该维度异常后继续其余查询。
- **实例连接失败**：返回明确连接错误信息，不输出数据库原始异常堆栈。
- 本技能仅做只读查询与异常识别，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

---

## 十五、版本记录

| 版本 | 日期 | 变更说明 |
|------|------|---------|
| v1.0.0 | 2026-08-21 | 初始版本：YashanDB 实时运行指标异常检测（指标异常识别），严格只读（safe_level=query）。覆盖数据库状态、Session、Wait、Redo、Memory、VM、Buffer、HA 八个维度的异常识别，基于官方明确状态、用户提供阈值、历史基线、多指标联合证据四类依据判定异常等级（正常/关注/异常/严重），不硬编码官方不存在的固定阈值。严格区分累计统计与当前状态/近期速率，不把累计值当实时异常指标。沿用已完成 Skill 的 V$ / GV$ / DV$ 作用域规则、实例标识规则、LAST_CALL_ET 语义、HA 主库/备库视图选择逻辑。不虚构 Buffer Hit Ratio。不替代 monitor-realtime（采集）/ diagnose-perf（根因诊断）等专项 Skill，发现异常方向后建议进入对应专项 Skill。 |
