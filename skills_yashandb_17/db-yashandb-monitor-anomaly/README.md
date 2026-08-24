# db-yashandb-monitor-anomaly

> YashanDB 实时运行指标异常检测技能（指标异常识别，safe_level: query）

## 一、能力简介

对 YashanDB 数据库 / 实例的**实时运行指标**进行异常检测，基于官方明确状态、用户提供阈值、历史基线、多指标联合证据，识别数据库运行中的异常状态、风险趋势与需要进一步分析的问题，输出异常指标、证据、风险等级（正常 / 关注 / 异常 / 严重）与建议进入的专项 Skill。

本 Skill 定位为"**指标异常识别**"：
- 不替代实时指标采集（`db-yashandb-monitor-realtime`，负责获取当前指标当前值）
- 不替代综合性能诊断（`db-yashandb-diagnose-perf`，负责根因深度诊断）
- 不替代慢 SQL 分析、AWR 历史分析、自动修复

**关键安全约束**：
- `safe_level = query`，仅做查询与异常识别，不执行任何变更；
- 本 Skill 基于当前时间点动态视图采集，严格区分**累计统计**与**当前瞬时状态 / 近期速率**，不把累计值当实时异常指标；
- **不硬编码 YashanDB 官方不存在的固定阈值**（如不写"CPU > 80% 一定异常""Session > 500 一定异常"）；
- 无用户提供阈值 / 历史基线时，只报告当前值，不强行判异常；
- **不使用 sleep / 延时采样方法伪造速率**，如需速率分析提示使用监控类 Skill 或 AWR 区间分析；
- **不依赖 `DESC` 命令前置确认字段**（`DESC` 属于客户端表结构查看能力，不能假设平台数据库驱动 / Agent 执行器一定支持）；本 Skill 依据 YashanDB 官方文档直接使用官方确认字段编写只读 `SELECT`，如某小版本字段确有差异则按异常处理回退；
- `V$SYSTEM_EVENT.TIME_WAITED` 单位为**毫秒**，`V$SYSTEM_WAIT_CLASS.TIME_WAITED` 单位为**微秒**，两者单位不同不可直接混用数值比较，且两者均为**累计统计非当前瞬时等待**；
- `V$REDOSTAT` 同时存在近期速率字段（`REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED`）与累计值字段（`TOTAL_WRITE_SIZE`），按字段语义区分，不得笼统称为累计值；
- `V$BUFFER_POOL_STATISTICS` 本身**无 Buffer Hit % 字段**，引用 Buffer Hit 时必须明确来自其他已确认统计来源，不虚构；
- `V$VMSTAT` 区分累计统计（`*_COUNT`）与当前状态（`CURR_*`），不将累计 swap 次数直接解释为当前 swap 速度；
- `V$SESSION.LAST_CALL_ET`（23.4.14+）在 `STATUS=ACTIVE` 时表示"会话变为活跃状态以来经过的时间"，**不无条件等同于"当前 SQL 已执行多久"**，优先用 `EXEC_START_TIME` 判断当前 SQL 开始时间；
- `V$DATABASE.OPEN_MODE=READ ONLY` **不能直接认为异常**，需结合 `DATABASE_ROLE` 与业务场景判断。

## 二、适用场景

- 当前运行指标异常识别（是否处于异常状态、是否需要关注）
- 风险趋势发现（多指标联合证据提示潜在风险方向）
- 需进一步分析的问题分流（识别后导向专项深度诊断 Skill）

## 三、触发话术示例

- "检测 YashanDB 当前运行指标有没有异常"
- "看看当前数据库有没有异常状态或风险趋势"
- "对 YashanDB 做一次异常识别"
- "当前指标是否正常，有没有需要关注的"
- "识别一下当前运行指标的风险，需要进入哪个专项分析"

## 四、入参说明

| 参数名 | 类型 | 是否必填 | 默认值 | 说明 |
|--------|------|---------|--------|------|
| `instance_host` | string | 是 | - | YashanDB 实例地址（host:port） |
| `top_n` | integer | 否 | 20 | TOP N 数量（异常会话 / 等待事件等排名） |
| `anomaly_scope` | string | 否 | `all` | 异常检测范围：`all`（综合）/ `session` / `wait` / `redo` / `memory` / `vm` / `buffer` / `ha` |

> 数据库状态（`V$DATABASE` / `V$INSTANCE` / `GV$INSTANCE`）始终作为基线检测（不论 `anomaly_scope`），用于确认角色、版本、状态等基础上下文。

## 五、安全边界（safe_level: query）

**严格只读**：仅做查询与异常识别，输出建议不执行变更。

### 5.1 严格禁止的操作

- DDL / DML
- `ALTER SYSTEM` / `ALTER DATABASE` / `ALTER SESSION`
- `STARTUP` / `SHUTDOWN`
- KILL SESSION（不执行 `ALTER SYSTEM KILL SESSION` / `DISCONNECT SESSION`）
- `COMMIT` / `ROLLBACK`
- `BACKUP` / `RESTORE` / `RECOVER`
- `SWITCHOVER` / `FAILOVER`
- 参数修改（不执行 `ALTER SYSTEM SET` / `ALTER SESSION SET`）
- 自动修复 / 自动调参 / 自动清理缓存 / 自动扩容
- **OS 命令**：不执行 `yasboot` / `systemctl` / `ps` / `top` / `df` / `du` 等

### 5.2 仅使用数据库只读视图

默认仅使用 YashanDB 官方动态视图（`V$` / `GV$` / `DV$`），不依赖 OS 命令与文件读取。

## 六、异常判断原则

> **核心原则**：异常检测必须基于以下四类依据之一，**禁止自行设计 YashanDB 官方不存在的固定阈值**。

| 依据类别 | 说明 |
|---------|------|
| **1. 官方明确状态** | 来自官方视图字段的明确状态值，可直接判定异常等级 |
| **2. 用户提供阈值** | 用户在调用时明确提供的阈值 / SLA |
| **3. 历史基线** | 用户提供或已有的历史基线用于对比 |
| **4. 多指标联合证据** | 多个维度证据组合指向同一风险方向 |

**无阈值时的输出要求**：如果没有用户提供阈值 / 历史基线，对于无法直接依据官方明确状态判定的指标，应输出"当前指标达到较高水平，是否异常需结合历史基线或业务容量确认"，即报告当前值 + 事实描述，不强行判异常。

## 七、异常等级定义

| 等级 | 含义 | 判定要求 |
|------|------|---------|
| **正常** | 状态符合预期，无异常 | 官方明确状态为正常值 |
| **关注** | 状态偏离预期或达较高水平，需结合上下文判断或持续观察 | 须说明依据（无阈值时只报告值，不强行判异常） |
| **异常** | 状态明显异常，需及时处理 | 官方明确异常状态或多指标联合证据 |
| **严重** | 状态严重异常，可能影响业务连续性或数据安全 | 官方明确严重异常状态 |

> **必须说明依据**：每个非"正常"等级的判定，必须说明来自四类依据的哪一类及具体证据。典型示例见 SKILL.md 第四章 4.3。

## 八、累计值 vs 当前值 / 速率区分

> 本 Skill 的核心准确性要求：必须严格区分**累计统计**、**当前瞬时状态**、**近期速率**三类字段，**不把累计值当实时异常指标**。

| 视图 | 累计统计字段（不可当实时异常） | 当前状态 / 近期速率字段（可直接参考） |
|------|------------------------------|--------------------------------------|
| `V$SYSTEM_EVENT` | `TOTAL_WAITS` / `TIME_WAITED`（实例启动以来累计，毫秒） | `AVERAGE_WAIT`（平均，非累计） |
| `V$SYSTEM_WAIT_CLASS` | `TOTAL_WAITS` / `TIME_WAITED`（累计，**微秒**，与 `V$SYSTEM_EVENT` 单位不同不可混用） | - |
| `V$REDOSTAT` | `TOTAL_WRITE_SIZE`（启动以来累计，字节） | `REDO_FLUSH_SPEED`（近 3 秒 KB/s）/ `CHECKPOINT_SPEED`（近 3 秒 KB/s）/ `AVR_CHECKPOINT_SPEED`（近 3000 秒 KB/s）/ `FREE_SPACE_SIZE`（当前剩余，字节） |
| `V$VMSTAT` | `ALLOC_COUNT` / `OPEN_COUNT` / `CLOSE_COUNT` / `FREE_COUNT` / `SWAP_OUT_COUNT` / `SWAP_IN_COUNT` / `IO_WAIT_COUNT` / `EXTEND_COUNT` | `CURR_OPEN` / `CURR_CLOSE` / `CURR_SWAP_OUT`（当前） |
| `V$GLOBAL_MPOOL` | `POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES`（累计次数） | `TOTAL_SIZE` / `USED_SIZE` / `FREE_SIZE`（当前快照） |

**关键约束**：
- 不得仅凭累计值大小说"当前异常"。
- 累计统计只能描述累计状态、排名和相对占比。
- `V$SYSTEM_EVENT` / `V$SYSTEM_WAIT_CLASS` 为累计统计，**不是当前瞬时等待**，判断当前等待优先用 `V$SESSION.WAIT_EVENT` / `WAIT_CLASS`。
- `V$REDOSTAT` 速率字段本身为官方定义的近期速率字段，可直接展示但需标注窗口长度，不得与 `TOTAL_WRITE_SIZE` 累计值混淆。
- 如需速率变化但当前 Skill 没有可靠时间窗口输入，应提示需要监控类 Skill 或已有监控数据，**不使用 sleep / 延时采样方法伪造速率**。

## 九、V$ / GV$ / DV$ 作用域要求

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

## 十、不同部署模式下的实例标识规则（非"部署模式判断"）

> **重要**：以下为"不同部署模式下的实例标识规则"，**不是"部署模式判断"**。`INSTANCE_NUMBER = 1` 本身**不能证明数据库一定是单机部署**。部署模式应来自明确的环境 / 拓扑 / 平台连接信息；在已知部署模式后，再根据官方规则选择 `INSTANCE_NUMBER` 或 `GROUP_ID` / `GROUP_NODE_ID` 作为实例标识。**不得仅凭 `INSTANCE_NUMBER` 反推出产品部署形态**。

| 部署模式 | 实例标识规则（已知部署模式后适用） |
|---------|--------------------------------|
| 单机部署 | `INSTANCE_NUMBER = 1`（仅在已知单机部署后使用，不作为反推部署模式的依据） |
| 共享集群部署 | `INSTANCE_NUMBER` 取自 `GV$INSTANCE.INSTANCE_NUMBER`，并以 `INST_ID` 区分不同实例 |
| 分布式集群部署 | `INSTANCE_NUMBER` 取自 `GV$INSTANCE.INSTANCE_NUMBER` |
| 存算一体分布式集群部署 | `INSTANCE_NUMBER` 取自 `GV$INSTANCE.GROUP_ID` 与 `GROUP_NODE_ID` 拼接，格式如 `'3-1'` |

> 部署模式判断依据来源：官方文档 - DBMS_AWR.AWR_REPORT 参数说明。本 Skill 在使用 `INSTANCE_NUMBER` 等字段前，应优先从环境信息获取部署模式，不假设、不反推。

## 十一、YashanDB 技术依据（全部来自官方文档）

> 所有视图、字段、状态值与单位均依据 YashanDB 官方文档确认，未套用 Oracle / MySQL，未杜撰。

| 维度 | 视图 | 关键官方字段 | 异常识别要点 |
|------|------|------------|------------|
| 数据库信息 | `V$DATABASE` | `DATABASE_NAME` / `DATABASE_ROLE`（PRIMARY/STANDBY/LOGICAL STANDBY/CASCADE STANDBY）/ `LOG_MODE` / `OPEN_MODE`（READ_ONLY/READ_WRITE/MOUNTED）/ `STATUS`（NORMAL/NEED REPAIR/REDO MISMATCH/ABNORMAL）/ `PROTECTION_MODE` / `SWITCHOVER_STATUS` / `CURRENT_SCN` | `STATUS=ABNORMAL` → 严重；`NEED REPAIR` / `REDO MISMATCH` → 异常；`READ ONLY` 不直接判异常 |
| 实例信息（本节点） | `V$INSTANCE` | `STATUS`（CLOSED/STARTED/MOUNTED/OPEN/OPEN UPGRADE）/ `VERSION` / `STARTUP_TIME` / `HOST_NAME` / `INSTANCE_NUMBER` / `INSTANCE_NAME` / `INSTANCE_ROLE`（MASTER_ROLE/NORMAL_ROLE）/ `DATABASE_STATUS`（ACTIVE/INSTANCE RECOVERY） | `STATUS` 非 `OPEN`（本应为 `OPEN`）→ 严重；`DATABASE_STATUS=INSTANCE RECOVERY` 长时间未恢复 → 严重 |
| 集群范围实例信息 | `GV$INSTANCE` | `INST_ID` / `GROUP_ID` / `GROUP_NODE_ID` / `STATUS` / `VERSION` / `STARTUP_TIME` / `HOST_NAME` / `INSTANCE_NUMBER` / `INSTANCE_NAME` / `INSTANCE_ROLE` | 集群范围多节点状态比对，按节点分别展示 |
| 当前会话 | `V$SESSION` | `SID` / `SERIAL#` / `USERNAME` / `STATUS`（ACTIVE/INACTIVE/KILLED）/ `SQL_ID` / `PREV_SQL_ID` / `WAIT_EVENT` / `WAIT_CLASS` / `EXEC_START_TIME` / `LAST_CALL_ET` / `PROGRAM` / `OSUSER` / `MACHINE` / `IP_ADDRESS` / `TYPE`（USER/BACKGROUND）/ `LOGON_TIME` | `KILLED` 残留 → 关注；长时间 `ACTIVE` 候选（按 `EXEC_START_TIME`）→ 关注；**不仅凭 `ACTIVE` 数量判定性能异常** |
| 系统级累计等待事件 | `V$SYSTEM_EVENT` | `EVENT` / `WAIT_CLASS` / `TOTAL_WAITS` / `TIME_WAITED`（**毫秒**）/ `AVERAGE_WAIT`（毫秒） | **累计统计，非当前瞬时等待**；累计非瞬时速率 |
| 系统级等待类别汇总 | `V$SYSTEM_WAIT_CLASS` | `WAIT_CLASS_ID` / `WAIT_CLASS#` / `WAIT_CLASS` / `TOTAL_WAITS` / `TIME_WAITED`（**微秒**）/ `TOTAL_WAITS_FG` / `TIME_WAITED_FG` | **累计统计，非当前瞬时等待**；单位与 `V$SYSTEM_EVENT` 不同不可混用 |
| Redo / Checkpoint | `V$REDOSTAT` | `REDO_FLUSH_SPEED`（近 3 秒 KB/s）/ `CHECKPOINT_SPEED`（近 3 秒 KB/s）/ `AVR_CHECKPOINT_SPEED`（近 3000 秒 KB/s）/ `FREE_SPACE_SIZE`（字节）/ `TOTAL_WRITE_SIZE`（字节，启动以来累计）/ `BATCH_COMMIT_DELAY`（us） | 速率字段与累计字段语义不同不得混淆；不把单一 redo 指标直接等同于磁盘瓶颈 |
| 内存池 | `V$GLOBAL_MPOOL` | `NAME` / `TOTAL_SIZE` / `USED_SIZE` / `FREE_SIZE` / `POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES` | **不仅凭 `USED_SIZE` 高判断异常**；`POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES` 为累计次数 |
| VM | `V$VMSTAT` | `SID` / `ALLOC_COUNT` / `OPEN_COUNT` / `CLOSE_COUNT` / `FREE_COUNT` / `SWAP_OUT_COUNT` / `SWAP_IN_COUNT` / `IO_WAIT_COUNT` / `EXTEND_COUNT` / `CURR_OPEN` / `CURR_CLOSE` / `CURR_SWAP_OUT` | 区分累计 `*_COUNT` 与当前 `CURR_*`，**不将累计 swap 次数直接解释为当前 swap 速度** |
| Buffer Pool | `V$BUFFER_POOL_STATISTICS` | `ID` / `SIZE` / `NUM_TOTAL` / `NUM_RESIDENT` / `NUM_MAIN` / `NUM_AUXILLIARY` / `NUM_WRITE` / `NUM_TEMP` | **该视图无 Buffer Hit % 字段**，不虚构 |
| 主备 / HA（主库侧） | `V$ARCHIVE_DEST_STATUS` / `GV$ARCHIVE_DEST_STATUS` | `DEST_ID` / `DEST_NAME` / `CONNECTION`（CONNECTED/DISCONNECTED）/ `STATUS`（NORMAL/PENDING/NEED REPAIR/UNKNOWN）/ `DATABASE_MODE` / `RECEIVED_SEQ#` / `APPLIED_SEQ#` / `SYNCHRONIZED`（YES/NO）/ `GAP_STATUS`（NO GAP/HAS GAP）/ `DB_UNIQUE_NAME` / `DISCONNECT_TIME` | `CONNECTION=DISCONNECTED` / `STATUS=NEED REPAIR` / `GAP_STATUS=HAS GAP` → 异常 |
| 主备 / HA（备库侧） | `V$REPLICATION_STATUS` / `GV$REPLICATION_STATUS` | `THREAD#` / `CONNECTION` / `STATUS` / `PEER_ROLE` / `PEER_MODE` / `PEER_ADDR` / `PEER_POINT` / `PEER_LFN` / `RECEIVED_POINT` / `RECEIVED_LFN` / `APPLIED_POINT` / `APPLIED_LFN` / `TRANSPORT_LAG`（毫秒）/ `APPLY_LAG`（毫秒）/ `APPLY_FINISH_TIME` / `GAP_SEQ#`（0=无 GAP）/ `ERROR` / `TIME_SINCE_LAST_MSG`（秒） | `CONNECTION=DISCONNECTED` / `STATUS=NEED REPAIR` / `GAP_SEQ# != 0` → 异常；**无 SLA 不硬编码延迟阈值，只报告当前状态 + 实际值** |

### HA 巡检流程（按节点角色选择视图，沿用 inspect 已确认逻辑）

1. **第一步**：通过 `V$DATABASE.DATABASE_ROLE` 确认当前节点角色
   - `DATABASE_ROLE=PRIMARY` → 当前节点为主库
   - `DATABASE_ROLE=STANDBY` / `LOGICAL STANDBY` → 当前节点为备库
2. **第二步（主库侧，`DATABASE_ROLE=PRIMARY` 且配置下游备库）**：使用 `V$ARCHIVE_DEST_STATUS` 检查下游备库状态
3. **第三步（备库侧，`DATABASE_ROLE=STANDBY` / `LOGICAL STANDBY`）**：使用 `V$REPLICATION_STATUS` 检查与上游主库的 redo 传输 / 回放状态
4. **"无记录"特别修正**：
   - `V$ARCHIVE_DEST_STATUS` 无记录不仅可能"未配置备库"，还可能因为当前连接的是没有下游备库的普通备库
   - `V$REPLICATION_STATUS` 在主库侧没有备库侧记录，不能直接判数据库异常
   - 必须结合 `DATABASE_ROLE` + 环境 / 拓扑关系 + 当前查询所在节点角色解释
5. **`TRANSPORT_LAG` / `APPLY_LAG` 阈值**：只报告实际值及相对情况，**没有组织 SLA 或明确基线时不得硬编码"超过 X ms 就是异常"**

## 十二、与其他 Skill 的职责边界

| Skill | 职责 | 与本 Skill 的区分 |
|-------|------|------------------|
| `db-yashandb-monitor-realtime` | 获取当前指标当前值（CPU / Session / Redo / Memory 当前值） | monitor-realtime 负责"采集当前值"；**本 Skill 负责"根据已有指标判断是否存在异常 / 是否需要关注 / 是否建议进入专项分析"** |
| `db-yashandb-diagnose-perf` | 综合性能体检 + 瓶颈方向定位（根因深度诊断） | diagnose-perf 负责根因深度诊断；**本 Skill 不生成复杂性能分析报告，不替代 diagnose-perf** |
| `db-yashandb-diagnose-slow-query` | 慢 SQL 深度诊断（执行计划 / AUTOTRACE / 根因） | 本 Skill 只识别"需进入慢 SQL 分析"方向，不查 `V$SQL_PLAN` / 不 `EXPLAIN` |
| `db-yashandb-diagnose-awr` | AWR 历史区间分析 | 本 Skill 不分析历史区间，只识别"需进入 AWR 分析"方向 |
| `db-yashandb-diagnose-deadlock` | 死锁 trace 解析 / 等待环重建 | 本 Skill 只识别死锁线索，不解析 trace |
| `db-yashandb-inspect` | 日常只读健康巡检 | inspect 为日常巡检；本 Skill 聚焦"实时运行指标异常识别" |

**本 Skill 特别禁止**：
- 实时指标采集（不替代 `monitor-realtime` 的采集职责）
- 综合性能诊断（不分析等待事件根因 / SQL 执行计划 / 不生成复杂性能分析报告）
- 慢 SQL 分析（不查 `V$SQL_PLAN` / 不 `EXPLAIN` / 不解读 AUTOTRACE）
- AWR 历史分析（不调用 `DBMS_AWR.AWR_REPORT`、不分析快照区间差值）
- 死锁 trace 解析（不解析 Deadlock graph / 不重建等待环）
- 自动修复 / 自动调参 / 自动清理缓存 / 自动扩容

## 十三、输出示例

```
========================================
YashanDB 实时运行指标异常检测报告
========================================

【检测时间】2026-08-21 10:30:00
【实例地址】192.168.1.10:1688
【检测范围】all
【部署模式】单机部署（来源：环境 / 拓扑信息，非 INSTANCE_NUMBER 反推）

----------------------------------------
一、总体状态
----------------------------------------
【总体状态】关注
【异常项数量】严重 0 项 / 异常 0 项 / 关注 3 项

----------------------------------------
二、异常项汇总
----------------------------------------
| 指标 | 当前值 | 判断 | 依据 | 风险等级 |
|------|--------|------|------|---------|
| VM 当前换出 | CURR_SWAP_OUT 非 0 | 当前存在换出 | 多指标联合证据（VM + 内存池） | 关注 |
| 内存池 FREE_SIZE 较低 | FREE_SIZE=... | 达较高水平，是否异常需结合历史基线确认 | 无历史基线，只报告值 | 关注 |
| KILLED 残留会话 | 2 个 | KILLED 状态会话残留 | 官方明确状态 | 关注 |

----------------------------------------
三、各指标分析
----------------------------------------
1. 数据库状态（事实）
   - V$DATABASE.STATUS: NORMAL  → 正常
   - V$INSTANCE.STATUS: OPEN  → 正常
   - V$INSTANCE.DATABASE_STATUS: ACTIVE  → 正常
   - DATABASE_ROLE: PRIMARY  OPEN_MODE: READ_WRITE

2. Session（事实 + 推断）
   - USER 会话：50（ACTIVE: 5, INACTIVE: 43, KILLED: 2）
   - KILLED 残留会话 2 个：SID=123, SID=456  → 关注（官方明确状态 KILLED）
   - 异常长时间 ACTIVE 候选（TOP 5，按 EXEC_START_TIME 排序）：
     SID=200, SQL_ID=abc123, EXEC_START_TIME=2026-08-21 10:25:00, WAIT_EVENT=enq: TX - row lock contention
     → 关注（EXEC_START_TIME 较早 + 行锁等待线索）
   （EXEC_START_TIME 表示当前 SQL 开始执行时间；LAST_CALL_ET 仅作会话活跃持续时间辅助，不冒充 SQL 精确执行时长）
   （不仅凭 ACTIVE 数量判定性能异常）

3. Wait（事实 + 推断）
   - 当前 ACTIVE 会话瞬时等待（V$SESSION.WAIT_EVENT / WAIT_CLASS）：
     SID=200: WAIT_EVENT=enq: TX - row lock contention, WAIT_CLASS=APPLICATION
   - 系统级累计等待 TOP 5（V$SYSTEM_EVENT，TIME_WAITED 单位毫秒，累计非瞬时）：
     1. EVENT=db file sequential read, WAIT_CLASS=USER I/O, TIME_WAITED=450000(ms)
   - 系统级等待类别汇总（V$SYSTEM_WAIT_CLASS，TIME_WAITED 单位微秒，与 V$SYSTEM_EVENT 不同）：
     USER I/O: TIME_WAITED=...（us）
   （SYSTEM_EVENT / SYSTEM_WAIT_CLASS 为累计统计，非当前瞬时等待）

4. Redo（事实 + 推断）
   - REDO_FLUSH_SPEED（近3秒 KB/s）: 5120
   - CHECKPOINT_SPEED（近3秒 KB/s）: 3072
   - AVR_CHECKPOINT_SPEED（近3000秒 KB/s）: 2800
   - FREE_SPACE_SIZE（字节）: 2147483648
   - TOTAL_WRITE_SIZE（字节，启动以来累计，不可当异常速度）: 53687091200
   （速率字段与累计字段语义不同，不得混淆；当前值是否异常需结合历史基线确认）

5. Memory（事实 + 推断）
   - V$GLOBAL_MPOOL: NAME=large_pool, TOTAL_SIZE=512MB, USED_SIZE=400MB, FREE_SIZE=112MB, POOL_EXTEND_TIMES=3, POOL_RECYCLE_TIMES=0
   → 关注：FREE_SIZE 达较高水平，是否异常需结合历史基线或业务容量确认（无基线只报告值）
   （不仅凭 USED_SIZE 高判断异常；POOL_EXTEND_TIMES 为累计次数）

6. VM（事实 + 推断）
   - V$VMSTAT: SWAP_OUT_COUNT（累计）=120, CURR_SWAP_OUT（当前）=2
   → 关注：CURR_SWAP_OUT 非 0，当前存在换出（当前状态证据）；结合内存池 FREE_SIZE 较低，可能存在内存压力
   （区分累计 *_COUNT 与当前 CURR_*，不将累计 swap 次数直接解释为当前 swap 速度）

7. Buffer（事实）
   - V$BUFFER_POOL_STATISTICS: ID=0, NUM_TOTAL=8192, NUM_RESIDENT=8192, NUM_WRITE=1024
   （该视图无 Buffer Hit % 字段，不虚构）

8. HA（事实 + 推断，仅当环境存在主备关系时）
   - DATABASE_ROLE=PRIMARY（当前节点为主库）
   - V$ARCHIVE_DEST_STATUS 无记录
   → 正常（无记录不直接判异常；主库未配置下游备库，或当前节点为没有下游备库的普通备库；需结合 DATABASE_ROLE 与环境 / 拓扑关系解释）

----------------------------------------
四、建议进入专项 Skill
----------------------------------------
- 行锁等待线索（死锁）→ db-yashandb-diagnose-deadlock
- 性能问题（根因深度诊断）→ db-yashandb-diagnose-perf
- 慢 SQL → db-yashandb-diagnose-slow-query
- 历史问题（AWR 区间分析）→ db-yashandb-diagnose-awr
- HA 状态巡检 → db-yashandb-inspect

----------------------------------------
五、无法确认事项
----------------------------------------
- 缺少历史基线：REDO_FLUSH_SPEED / 等待累计 / 内存占用等无法判断是否明显偏离
- 缺少组织 SLA：（如配置主备时）TRANSPORT_LAG / APPLY_LAG 无法判定是否异常
- 缺少业务容量：ACTIVE 会话数量 / 内存占用等无法判定是否超容量
（以上情形只报告当前值，不强行判异常）

========================================
本检测为严格只读（safe_level: query），未执行任何变更操作。
========================================
```

## 十四、异常处理

- **部署模式不支持某视图**：依据官方文档确认视图在当前部署模式下的可用性，不支持时明确提示并跳过该维度，不假设一定可用。
- **视图 / 字段不存在**：本 Skill 依据 YashanDB 官方文档固定使用官方确认字段，**不在执行流程中依赖 `DESC` 命令前置确认**。如某个小版本字段确有差异，查询失败时按异常处理回退：明确版本条件或回退到更小的、官方确认稳定的字段集合，不杜撰不存在的字段。
- **`V$SESSION.LAST_CALL_ET` 字段不存在**（版本 < 23.4.14）：回退使用 `EXEC_START_TIME`（TIMESTAMP 类型）进行辅助判断，不使用未经确认的计算语法。`LAST_CALL_ET` 仅作会话活跃持续时间辅助指标，不冒充当前 SQL 精确执行时长。
- **累计值无法直接转换为速率**：如需速率分析（QPS / TPS / 每秒等待），提示用户使用监控类 Skill 或 AWR 区间分析（`db-yashandb-diagnose-awr`），不在本 Skill 中使用 sleep / 延时采样方法伪造速率。`V$REDOSTAT` 的 `REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED` 本身为官方定义的速率字段，可直接展示但需标注窗口长度，不与累计值混淆。
- **单位混淆**：`V$SYSTEM_EVENT.TIME_WAITED` 为毫秒，`V$SYSTEM_WAIT_CLASS.TIME_WAITED` 为微秒，跨视图比较必须先换算，异常情况下若单位不确定则放弃跨视图比较，只单独展示。
- **HA "无记录"**：`V$ARCHIVE_DEST_STATUS` / `V$REPLICATION_STATUS` 无记录需结合 `DATABASE_ROLE` 与环境 / 拓扑关系解释，不直接判异常。
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 本技能仅做只读查询与异常识别，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 十五、版本记录

- v1.0.0（2026-08-21）：新建。YashanDB 实时运行指标异常检测（指标异常识别），严格只读（safe_level=query），单一职责。覆盖数据库状态、Session、Wait、Redo、Memory、VM、Buffer、HA 八个维度的异常识别，基于官方明确状态、用户提供阈值、历史基线、多指标联合证据四类依据判定异常等级（正常/关注/异常/严重），不硬编码 YashanDB 官方不存在的固定阈值，无阈值时只报告当前值不强行判异常。严格区分累计统计与当前状态/近期速率，不把累计值当实时异常指标。沿用已完成 Skill 的 V$ / GV$ / DV$ 作用域规则、实例标识规则、LAST_CALL_ET 语义（23.4.14+ STATUS=ACTIVE 时表示会话变为活跃状态以来经过的时间，不冒充当前 SQL 精确执行时长）、HA 主库/备库视图选择逻辑。不虚构 Buffer Hit Ratio（V$BUFFER_POOL_STATISTICS 无此字段）。不将 READ ONLY 直接判为异常。不替代 monitor-realtime（采集）/ diagnose-perf（根因诊断）等专项 Skill，发现异常方向后建议进入对应专项 Skill。
