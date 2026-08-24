# YashanDB 综合性能诊断 说明文档

## 能力简介
本技能为**严格只读**的综合性能诊断分析技能，对 YashanDB 当前数据库实例/集群进行多维度性能体检，从系统负载、等待事件、会话、SQL、Buffer Pool、VM、Redo、Plan Cache、内存池等维度只读采集当前状态，组合多维度证据识别当前主要性能瓶颈方向，输出诊断结论、证据链及后续专项诊断方向建议。

本 Skill 定位为**综合体检 + 瓶颈方向定位**，不是某一个专项问题的深度诊断 Skill：
- 不替代慢查询深度诊断（`db-yashandb-diagnose-slow-query`）
- 不替代 AWR 区间分析（`db-yashandb-diagnose-awr`）
- 不替代死锁 trace 解析（`db-yashandb-diagnose-deadlock`）

发现具体瓶颈方向后，建议进入对应专项 Skill 做深度诊断。

**关键安全约束**：
- `safe_level = query`，仅做查询与诊断，不执行任何变更；
- 本 Skill 基于当前时间点的动态视图采集，反映的是实例启动以来的**累计统计**与**当前瞬时状态**，**不等同于 AWR 快照区间差值**；
- **不使用 sleep / 延时采样方法伪造速率**，如需速率分析提示使用监控类 Skill 或 AWR 区间分析；
- **不依赖 `DESC` 命令前置确认字段**（`DESC` 属于客户端表结构查看能力，不能假设平台数据库驱动 / Agent 执行器一定支持）；本 Skill 依据 YashanDB 官方文档直接使用官方确认字段编写只读 `SELECT`，如某小版本字段确有差异则按异常处理回退，不在执行流程中依赖 `DESC`；
- `V$SYSTEM_EVENT.TIME_WAITED` 单位为**毫秒**，`V$SYSTEM_WAIT_CLASS.TIME_WAITED` 单位为**微秒**，两者单位不同不可直接混用数值比较；
- `V$REDOSTAT` 同时存在近期速率字段（`REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED`）与累计值字段（`TOTAL_WRITE_SIZE`），按字段语义区分，不得笼统称为累计值；
- `V$BUFFER_POOL_STATISTICS` 本身**无 Buffer Hit % 字段**，引用 Buffer Hit 时必须明确来自其他已确认统计来源；
- `V$VMSTAT` 使用官方字段名（`SWAP_OUT_COUNT` / `CURR_SWAP_OUT` 等），不使用来源不明的 "VM Swapped Out Blocks"；
- `V$SESSION.LAST_CALL_ET`（23.4.14+）在 `STATUS=ACTIVE` 时表示"会话变为活跃状态以来经过的时间"，**不无条件等同于"当前 SQL 已执行多久"**，优先用 `EXEC_START_TIME` 判断当前 SQL 开始时间。

## 适用场景
- 数据库整体性能体检（综合巡检）
- 当前性能瓶颈方向定位（不知道瓶颈在哪，需多维度扫描）
- 多维度证据关联分析（等待事件 + SQL + 会话 + 资源组合判断）
- 性能问题分诊（识别后导向专项深度诊断 Skill）

## 触发话术
- "帮我做一轮 YashanDB 综合性能体检"
- "当前数据库性能怎么样，瓶颈在哪"
- "帮我从多个维度分析一下数据库性能"
- "看看当前数据库有没有性能问题"
- "分析一下等待事件和 SQL 负载"
- "帮我定位当前性能瓶颈方向"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 |  | YashanDB 实例地址（host:port） |
| top_n | integer | 否 | 20 | TOP N 数量（等待事件/SQL/会话等排名） |
| analysis_focus | string | 否 | all | 分析重点：all / status / wait_event / session / sql / buffer_pool / vm / redo / memory |

## 输出示例
```
=== 数据库 / 部署模式信息 ===
DATABASE_NAME: sales  DATABASE_ROLE: PRIMARY
STATUS: OPEN  VERSION: 23.4.14.x
STARTUP_TIME: 2026-08-01 08:00:00
HOST_NAME: yasdb01  INSTANCE_NUMBER: 1  INSTANCE_NAME: yasdb
INSTANCE_ROLE: PRIMARY
部署模式：单机部署（部署模式来自环境/拓扑/平台连接信息，不凭 INSTANCE_NUMBER 反推）
（集群环境会展示 GV$INSTANCE 的 INST_ID / GROUP_ID / GROUP_NODE_ID 等，按节点分别展示）

=== 当前诊断数据范围 ===
数据来源：当前时间点动态视图采集
数据性质：实例启动以来累计统计 + 当前瞬时状态
提示：本数据不等同于 AWR 快照区间差值；如需速率分析（QPS/TPS），建议使用监控类 Skill 或 AWR 区间分析

=== 系统统计概览（V$SYSSTAT，累计值） ===
（官方字段 STATISTIC# / NAME / CLASS / VALUE）
提示：VALUE 为对应统计项的累计统计值，不同 NAME 量纲可能不同（次数/时间/字节等），不可直接横向比较或求和；不直接称为"当前 QPS/TPS"

=== Top 等待类别 / 等待事件（V$SYSTEM_EVENT 与 V$SYSTEM_WAIT_CLASS，累计值） ===
注意：V$SYSTEM_EVENT.TIME_WAITED 单位为毫秒；V$SYSTEM_WAIT_CLASS.TIME_WAITED 单位为微秒，两者不可直接混用
1. EVENT: db file sequential read  WAIT_CLASS: USER I/O
   TOTAL_WAITS: 125000  TIME_WAITED: 450000(ms)  AVERAGE_WAIT: 3.6(ms)
2. EVENT: log file sync  WAIT_CLASS: COMMIT
   TOTAL_WAITS: 8500  TIME_WAITED: 180000(ms)  AVERAGE_WAIT: 21.2(ms)
提示：USER I/O 累计等待时间占比偏高，需结合 SQL 排名与对象热点综合确认
     注意：以上为实例启动以来累计值，非当前瞬时速率

=== 活跃会话（V$SESSION） ===
SID=1234  USERNAME: APP_USER  STATUS: ACTIVE
  SQL_ID: 8xk1p2q3r4s5t  WAIT_EVENT: db file sequential read  WAIT_CLASS: USER I/O
  EXEC_START_TIME: 2026-08-20 10:00:00  LAST_CALL_ET: 120(s)
提示：EXEC_START_TIME 表示当前 SQL 开始执行时间；LAST_CALL_ET=120s 仅表示会话活跃持续时间，
     不冒充"当前 SQL 已运行 120 秒"。如需判断当前 SQL 长时间执行，优先以 EXEC_START_TIME 为准。

=== 高负载 SQL 候选（V$SQLAREA） ===
累计耗时 TOP5：
1. SQL_ID: 8xk1p2q3r4s5t  ELAPSED_TIME: 40875600000(us)  EXECUTIONS: 12580
   DISK_READS: 2450000  BUFFER_GETS: 8200000  CPU_TIME: 95000000(us)
平均耗时 TOP5：
1. SQL_ID: 3jd5aq4g9t7gf  AVG_ELAPSED: 3250000(us)  EXECUTIONS: 850
   DISK_READS: 980000  BUFFER_GETS: 3200000
提示：SQL 8xk1p2q3r4s5t 累计耗时与磁盘读均排第一，需进入慢查询诊断深度分析

=== Buffer Pool（V$BUFFER_POOL_STATISTICS） ===
（官方字段 ID / SIZE / NUM_TOTAL / NUM_RESIDENT / NUM_MAIN / NUM_AUXILLIARY / NUM_WRITE / NUM_TEMP）
提示：该视图本身无 Buffer Hit % 字段，不凭单一指标直接判定内存不足，需结合物理读、SQL 排名、USER I/O 等待综合判断

=== VM（V$VMSTAT） ===
（官方字段 SID / ALLOC_COUNT / OPEN_COUNT / CLOSE_COUNT / FREE_COUNT / SWAP_OUT_COUNT / SWAP_IN_COUNT / IO_WAIT_COUNT / EXTEND_COUNT / CURR_OPEN / CURR_CLOSE / CURR_SWAP_OUT）
提示：SWAP_OUT_COUNT / CURR_SWAP_OUT 偏高提示可能 VM 不足，需综合确认

=== Redo / Checkpoint（V$REDOSTAT） ===
（官方字段 REDO_FLUSH_SPEED[近3秒 KB/s] / CHECKPOINT_SPEED[近3秒 KB/s] / AVR_CHECKPOINT_SPEED[近3000秒 KB/s] / FREE_SPACE_SIZE[字节] / TOTAL_WRITE_SIZE[字节，启动以来累计] / BATCH_COMMIT_DELAY[us，COMMIT_LOGGING=BATCH 时提交到刷盘延迟]）
提示：速率字段与累计字段语义不同，不得混淆；不把单一 redo 指标直接等同于磁盘瓶颈

=== 内存池 / 游标 / Plan Cache ===
V$GLOBAL_MPOOL（NAME / TOTAL_SIZE / USED_SIZE / FREE_SIZE / POOL_EXTEND_TIMES / POOL_RECYCLE_TIMES）
V$OPEN_CURSOR（SID / USER_NAME / STMT_ID / STATUS / PMEM_USED_SIZE / GMEM_USED_SIZE / SQL_ID）
V$PLANCACHE（SQL_POOL_ID / SQL_PART_ID / MPOOL_NAME / LRU_COUNT / CREATE_TOTAL / REUSE_TOTAL / INVALIDATE_TOTAL / RECYCLE_TOTAL / CURR_ACTIVE / CURR_INACTIVE / CURR_INVALID / CURR_ACTIVE_BLOCKS / CURR_INACTIVE_BLOCKS / CURR_INVALID_BLOCKS）

=== 综合瓶颈候选 Top 1~3（基于多维度证据，避免绝对化） ===
1. I/O 可能存在瓶颈：
   证据：USER I/O 等待累计时间占比偏高 + 高磁盘读 SQL + Buffer Hit 待确认（需综合确认）
   下一步：db-yashandb-diagnose-slow-query / 索引设计类 Skill
2. 可能存在全表扫描：
   证据：高逻辑读 SQL + 高磁盘读 SQL + USER I/O 等待（需结合执行计划确认）
   下一步：db-yashandb-diagnose-slow-query
3. 解析开销可能较高：
   证据：高解析次数 SQL + PARSE_CALLS 接近 EXECUTIONS（需结合基线与 LOADS/VERSION_COUNT 确认）
   下一步：参数调优类 Skill

=== 推断与待确认事项 ===
- 累计值无法直接转换为速率，如需 QPS/TPS 建议使用监控类 Skill 或 AWR 区间分析
- Buffer Hit / VM / Redo 等指标需结合历史基线判断是否明显偏离
- SQL 根因（全表扫描 / 索引失效 / 统计信息陈旧）需进入慢查询诊断确认

=== 推荐进入的下一专项 Skill ===
- SQL 深度诊断（执行计划 / AUTOTRACE / 慢 SQL 根因）→ db-yashandb-diagnose-slow-query
- 历史时间段异常分析 → db-yashandb-diagnose-awr
- 死锁线索深度分析 → db-yashandb-diagnose-deadlock
- 参数/资源调优 → 参数调优类 Skill
```

## 安全边界
- 安全等级为 `query`（只读安全），仅做查询与诊断。
- **不执行 DDL / DML**、不创建 / 删除索引、不刷新统计信息、不修改数据库参数。
- **不执行 `ALTER SYSTEM` / `ALTER SESSION`**（含不修改内存参数 / redo 参数 / 任何数据库参数）。
- **不 KILL SESSION**（不执行 `ALTER SYSTEM KILL SESSION` / `DISCONNECT SESSION`）。
- **不执行 `COMMIT` / `ROLLBACK`**，不修改事务。
- **不清理共享池 / Plan Cache**、不刷新统计信息、不创建 / 删除索引。
- **不自动生成 AWR 报告**（不调用 `DBMS_AWR.AWR_REPORT`）。
- **不自动获取 AUTOTRACE**（不执行 `ALTER SESSION SET statistics_level` / `SET AUTOTRACE`）。
- **不深度解析 deadlock trace**（交由 `db-yashandb-diagnose-deadlock`）。
- **不自动 SQL 改写**、**不自动索引创建**、**不自动参数调优**。
- **不使用 sleep / 延时采样方法伪造速率**。
- 不调用其他 Skill、不终止会话、单次执行耗时 ≤3s，无第三方依赖、无外部资源引用。

## 禁用场景
- 不执行 DDL / DML
- 不执行 `ALTER SYSTEM` / `ALTER SESSION`
- 不 KILL SESSION / 不强制终止会话
- 不 `COMMIT` / `ROLLBACK` / 不修改事务
- 不修改数据库参数 / 内存参数 / redo 参数
- 不清理共享池 / Plan Cache
- 不刷新统计信息（不执行 `DBMS_STATS` 包相关过程）
- 不创建 / 删除索引
- 不自动调优、不自动修复
- 不自动生成 AWR 报告（不调用 `DBMS_AWR.AWR_REPORT`）
- 不自动获取 AUTOTRACE（不执行 `ALTER SESSION SET statistics_level` / `SET AUTOTRACE`）
- 不深度解析 deadlock trace（交由 `db-yashandb-diagnose-deadlock`）
- 不自动 SQL 改写
- 不自动索引创建
- 不自动参数调优
- 不使用 sleep / 延时采样方法伪造速率
- 不把当前累计 V$ 指标冒充 AWR 快照区间差值
- 不做慢 SQL 深度诊断 / AWR 区间分析 / 死锁 trace 解析（交由对应专项 Skill）
- 不调用其他 Skill

## 累计指标特别要求
本 Skill 的重要准确性要求：`V$SYSSTAT`、`V$SYSTEM_EVENT`、`V$SYSTEM_WAIT_CLASS` 等很多指标为**实例启动以来累计值**。注意 `V$REDOSTAT` 同时存在"近期速率"字段与"启动以来累计"字段，必须按字段语义区分，不得笼统称为"累计值"。

**不得仅凭以下情况直接说"当前负载很高"**：
- `V$SYSSTAT.VALUE` 很大
- `V$SYSTEM_EVENT.TOTAL_WAITS` / `TIME_WAITED` 很大
- `V$SYSTEM_WAIT_CLASS.TOTAL_WAITS` / `TIME_WAITED` 很大
- `V$REDOSTAT.TOTAL_WRITE_SIZE` 很大（该字段为启动以来累计）

**如果没有两个时间点的数据或可靠基线**：
- 累计统计字段（如 `V$SYSSTAT.VALUE`、`V$SYSTEM_EVENT.TIME_WAITED`、`V$REDOSTAT.TOTAL_WRITE_SIZE` 等）只能描述累计状态、排名和相对占比
- 不能伪造 QPS / TPS / 每秒速率
- 不能把累计值伪装成当前速率
- `V$REDOSTAT.REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` 本身为近3秒平均速率字段，可直接展示但需按官方语义标注窗口长度，不得与累计值混淆

**如果需要速率变化但当前 Skill 没有可靠时间窗口输入**：
- 应提示需要监控类 Skill 或已有监控数据
- **不在 Skill 中使用未经规范确认的 sleep / 延时采样方法**

## V$ / GV$ / DV$ 作用域要求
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

## 不同部署模式下的实例标识规则（非"部署模式判断"）

> **重要**：以下为"不同部署模式下的实例标识规则"，**不是"部署模式判断"**。`INSTANCE_NUMBER = 1` 本身**不能证明数据库一定是单机部署**。部署模式应来自明确的环境 / 拓扑 / 平台连接信息；在已知部署模式后，再根据官方规则选择 `INSTANCE_NUMBER` 或 `GROUP_ID` / `GROUP_NODE_ID` 作为实例标识。**不得仅凭 `INSTANCE_NUMBER` 反推出产品部署形态**。

| 部署模式 | 实例标识规则（已知部署模式后适用） |
|---------|--------------------------------|
| 单机部署 | `INSTANCE_NUMBER = 1`（仅在已知单机部署后使用，不作为反推部署模式的依据） |
| 共享集群部署 | `INSTANCE_NUMBER` 取自 `GV$INSTANCE.INSTANCE_NUMBER`，并以 `INST_ID` 区分不同实例 |
| 分布式集群部署 | `INSTANCE_NUMBER` 取自 `GV$INSTANCE.INSTANCE_NUMBER` |
| 存算一体分布式集群部署 | `INSTANCE_NUMBER` 取自 `GV$INSTANCE.GROUP_ID` 与 `GROUP_NODE_ID` 拼接，格式如 `'3-1'` |

> 部署模式判断依据来源：官方文档 - DBMS_AWR.AWR_REPORT 参数说明。本 Skill 在使用 `INSTANCE_NUMBER` 等字段前，应优先从环境信息获取部署模式，不假设、不反推。

## 诊断原则
禁止单指标直接定根因。例如：

| 单一指标 | 不直接等同于 |
|---------|------------|
| USER I/O 高 | 一定缺索引 |
| DB CPU 高 | 一定 CPU 瓶颈 |
| Buffer Hit 较低 | 一定内存不足 |
| Redo 等待高 | 一定磁盘故障 |
| 某 SQL 累计耗时最高 | 一定是最慢的单次 SQL |
| Plan Cache 占用高 | 一定存在泄漏 |

统一采用：**事实证据 → 多维度关联 → 可能原因 → 待确认项 → 下一步专项诊断**。

## YashanDB 技术依据
本技能所用视图均来源于 YashanDB 官方文档（23.4 版本），**直接使用官方确认字段编写只读 `SELECT`，不依赖 `DESC` 命令前置确认**（`DESC` 属于客户端表结构查看能力，不能假设平台数据库驱动 / Agent 执行器一定支持）。

> **版本兼容说明**：YashanDB 23.4 各小版本字段与能力可能存在差异，本 Skill 不假设所有小版本完全一致。如某小版本字段确有差异，查询失败时按异常处理回退：明确版本条件或回退到更小的、官方确认稳定的字段集合，不杜撰不存在的字段。

### 官方确认字段视图

#### V$DATABASE（来源：参考手册 - 系统视图 - 动态性能视图）
- 字段：`DATABASE_ID` / `DATABASE_NAME` / `DATABASE_ROLE`（非 `ROLE`，值为 PRIMARY / STANDBY / LOGICAL STANDBY / CASCADE STANDBY）

#### V$INSTANCE / GV$INSTANCE（来源：参考手册 - 系统视图 - 动态性能视图）
- `V$INSTANCE`：`STATUS` / `VERSION` / `STARTUP_TIME` / `HOST_NAME` / `INSTANCE_NUMBER` / `INSTANCE_NAME` / `INSTANCE_ROLE`
- `GV$INSTANCE`（集群范围）：`INST_ID` / `GROUP_ID` / `GROUP_NODE_ID` / `STATUS` / `VERSION` / `STARTUP_TIME` / `HOST_NAME` / `INSTANCE_NUMBER` / `INSTANCE_NAME` / `INSTANCE_ROLE`
- GV$ 结果解释严格按官方语义：单机等同 V$；共享集群汇聚所有实例并用 `INST_ID` 区分；分布式 CN 节点汇聚所有节点、其他节点等同 V$
- 不同部署模式下的实例标识规则（**非"部署模式判断"，不凭 `INSTANCE_NUMBER` 反推部署形态**）：
  - 单机部署：`INSTANCE_NUMBER = 1`（仅在已知单机部署后使用，不作为反推部署模式的依据）
  - 共享集群部署：`INSTANCE_NUMBER` 取自 `GV$INSTANCE.INSTANCE_NUMBER`，并以 `INST_ID` 区分
  - 分布式集群部署：`INSTANCE_NUMBER` 取自 `GV$INSTANCE.INSTANCE_NUMBER`
  - 存算一体分布式集群部署：`INSTANCE_NUMBER` 取自 `GV$INSTANCE.GROUP_ID` 与 `GROUP_NODE_ID` 拼接，格式如 `'3-1'`
  - 部署模式判断依据来源：官方文档 - DBMS_AWR.AWR_REPORT 参数说明

#### V$SYSSTAT（来源：参考手册 - 系统视图 - 动态性能视图）
- 官方字段：`STATISTIC#` / `NAME` / `CLASS` / `VALUE`
- `V$SYSSTAT` 记录当前实例所有会话统计项的累计值；`VALUE` 为对应统计项的统计值
- 每个 `NAME` 的具体含义和量纲必须按官方统计项定义解释（可能为次数、时间、字节等不同量纲）
- **不同 `NAME` 的 `VALUE` 不得因数值大小直接横向比较或求和**；不得仅凭 `VALUE` 大小直接判断当前负载

#### V$SYSTEM_EVENT（来源：参考手册 - 系统视图 - 动态性能视图）
- 字段语义与单位：
  - `TOTAL_WAITS`：累计等待次数
  - `TIME_WAITED`：累计等待时间，单位**毫秒**
  - `AVERAGE_WAIT`：平均等待时间，单位**毫秒**（平均指标，非累计值）
- 累计统计不能冒充当前瞬时速率

#### V$SYSTEM_WAIT_CLASS（来源：参考手册 - 系统视图 - 动态性能视图）
- 官方字段：`WAIT_CLASS_ID` / `WAIT_CLASS#` / `WAIT_CLASS` / `TOTAL_WAITS` / `TIME_WAITED` / `TOTAL_WAITS_FG` / `TIME_WAITED_FG`
- **`TIME_WAITED` 单位：微秒**（与 `V$SYSTEM_EVENT.TIME_WAITED` 单位不同，跨视图比较必须先换算，不可直接混用）

#### V$SESSION（来源：参考手册 - 系统视图 - 动态性能视图）
- 字段：`SID` / `SERIAL#` / `USERNAME` / `STATUS` / `SQL_ID` / `PREV_SQL_ID` / `WAIT_EVENT` / `WAIT_CLASS` / `EXEC_START_TIME` / `PROGRAM` / `OSUSER` / `MACHINE` / `IP_ADDRESS` / `TYPE` 等
- **等待类别 `WAIT_CLASS` 优先从 `V$SESSION` 获取**
- **`LAST_CALL_ET` 语义（避免误用）**：在 YashanDB 23.4.14+ 中，当 `STATUS = 'ACTIVE'` 时，`LAST_CALL_ET` 表示"会话变为活跃状态以来经过的时间"（单位：秒）。**它不能无条件等同于"当前 SQL 已执行多久"**。判断当前 SQL 长时间执行优先展示 `EXEC_START_TIME`，再结合当前时间和 `LAST_CALL_ET` 做辅助判断。低于 23.4.14 回退 `EXEC_START_TIME`，**不使用未经确认的时间计算语法**。

#### V$SESSION_WAIT（来源：参考手册 - 系统视图 - 动态性能视图）
- **依据官方文档：仅含两个字段 `SID` 与 `WAIT_EVENT`**
- **不存在** `EVENT` / `WAIT_CLASS` / `WAIT_TIME` / `STATE` / `P1` / `P2` / `P3` 等字段
- 等待类别从 `V$SESSION.WAIT_CLASS` 获取

#### V$SESSION_EVENT（来源：参考手册 - 系统视图 - 动态性能视图）
- 字段：`SID` / `EVENT` / `WAIT_CLASS` / `TOTAL_WAITS` / `TIME_WAITED` / `AVERAGE_WAIT`
- `TIME_WAITED` 单位：毫秒
- 提供会话级**累计等待**统计

#### V$SQLAREA / V$SQL（来源：参考手册 - 系统视图 - 动态性能视图）
- `V$SQLAREA` 字段：`SQL_TEXT` / `SQL_FULLTEXT` / `SQL_ID` / `PARSE_CALLS` / `FETCHES` / `EXECUTIONS` / `DISK_READS` / `ELAPSED_TIME` / `CPU_TIME` / `BUFFER_GETS` / `LOADS` / `VERSION_COUNT` / `INVALIDATIONS` 等
- `ELAPSED_TIME` / `CPU_TIME` 单位：微秒
- **累计耗时排序**用 `ORDER BY ELAPSED_TIME DESC`；**平均耗时排序**用 `ORDER BY ELAPSED_TIME / NULLIF(EXECUTIONS, 0) DESC`，二者不可混淆
- `V$SQL` 为子游标级 SQL 统计

#### V$BUFFER_POOL_STATISTICS（来源：参考手册 - 系统视图 - 动态性能视图）
- 官方字段：`ID` / `SIZE` / `NUM_TOTAL` / `NUM_RESIDENT` / `NUM_MAIN` / `NUM_AUXILLIARY` / `NUM_WRITE` / `NUM_TEMP`
- **该视图本身没有 Buffer Hit % 字段**，引用 Buffer Hit 必须明确来自其他已确认统计来源（如 `V$SYSSTAT` 中相关统计项按 `NAME` 匹配）

#### V$VMSTAT（来源：参考手册 - 系统视图 - 动态性能视图）
- 官方字段：`SID` / `ALLOC_COUNT` / `OPEN_COUNT` / `CLOSE_COUNT` / `FREE_COUNT` / `SWAP_OUT_COUNT` / `SWAP_IN_COUNT` / `IO_WAIT_COUNT` / `EXTEND_COUNT` / `CURR_OPEN` / `CURR_CLOSE` / `CURR_SWAP_OUT`
- **不使用来源不明的 "VM Swapped Out Blocks" 作为字段名**
- `SWAP_OUT_COUNT`（累计换出次数）/ `CURR_SWAP_OUT`（当前换出值）等需区分累计值与当前值

#### V$REDOSTAT（来源：参考手册 - 系统视图 - 动态性能视图）
- 官方字段：`REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED` / `FREE_SPACE_SIZE` / `TOTAL_WRITE_SIZE` / `BATCH_COMMIT_DELAY`
- **字段语义与单位（严格按官方定义，不混淆）**：
  - `REDO_FLUSH_SPEED`：最近 3 秒平均 redo 刷盘速度，**KB/s**（近期速率字段，非累计值）
  - `CHECKPOINT_SPEED`：最近 3 秒平均 checkpoint 推进速度，**KB/s**（近期速率字段，非累计值）
  - `AVR_CHECKPOINT_SPEED`：最近 3000 秒平均速度，**KB/s**（长窗口速率字段，非累计值）
  - `FREE_SPACE_SIZE`：redo 剩余空间，**字节**（当前状态字段）
  - `TOTAL_WRITE_SIZE`：数据库启动以来 redo 写入总大小，**字节**（启动以来累计值）
  - `BATCH_COMMIT_DELAY`：当 `COMMIT_LOGGING=BATCH` 时，事务提交到触发 redo 刷盘的延迟时间，单位**微秒（us）**
- **不得把 `V$REDOSTAT` 所有字段都称为"实例启动以来累计值"**

#### V$GLOBAL_MPOOL（来源：参考手册 - 系统视图 - 动态性能视图）
- 官方字段：`NAME` / `TOTAL_SIZE` / `USED_SIZE` / `FREE_SIZE` / `POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES`

#### V$OPEN_CURSOR（来源：参考手册 - 系统视图 - 动态性能视图）
- 官方字段：`SID` / `USER_NAME` / `STMT_ID` / `STATUS` / `PMEM_USED_SIZE` / `GMEM_USED_SIZE` / `SQL_ID`

#### V$PLANCACHE（来源：参考手册 - 系统视图 - 动态性能视图）
- 官方字段：`SQL_POOL_ID` / `SQL_PART_ID` / `MPOOL_NAME` / `LRU_COUNT` / `CREATE_TOTAL` / `REUSE_TOTAL` / `INVALIDATE_TOTAL` / `RECYCLE_TOTAL` / `CURR_ACTIVE` / `CURR_INACTIVE` / `CURR_INVALID` / `CURR_ACTIVE_BLOCKS` / `CURR_INACTIVE_BLOCKS` / `CURR_INVALID_BLOCKS`

### WAIT_CLASS 类别（来源：参考手册 - 等待事件）
- `APPLICATION` / `CONCURRENCY` / `COMMIT` / `USER I/O` / `SYSTEM I/O` / `OTHER` / `IDLE` / `NETWORK` / `CONFIGURATION` / `CLUSTER` / `DISTRIBUTED`

### 分布式集群视图
- 分布式集群可使用对应的 `DV$` 前缀视图查看所有节点汇聚信息，字段含义与 `V$` 视图一致
- **`GV$` 不允许与 `DV$` 做关联查询**
- **分布式环境下 `GV$` 暂时不能与用户表关联**
- **不得把不同节点的累计值直接相加后称为"集群总等待"**，应按节点分别展示
- 如果某视图没有对应 `GV$` / `DV$` 版本，不得自行杜撰

## 与其他 Skill 的职责边界

本 Skill 可以发现并建议进入以下专项 Skill：

| 发现 | 建议进入 |
|------|---------|
| 某 SQL 占用明显 | `db-yashandb-diagnose-slow-query`（执行计划 / AUTOTRACE / 慢 SQL 根因深度诊断） |
| 历史某时间段异常 | `db-yashandb-diagnose-awr`（AWR 快照区间分析） |
| 发现死锁线索 | `db-yashandb-diagnose-deadlock`（死锁 trace 解析 / 等待环重建） |
| 参数/资源调优需求 | 参数调优类 Skill |
| 索引设计需求 | 索引设计类 Skill |
| 统计信息刷新需求 | 统计刷新类 Skill |

**本 Skill 不复制这些专项 Skill 的完整诊断流程**。特别禁止：
- 自动生成 AWR
- 自动获取 AUTOTRACE
- 深度解析 deadlock trace
- 自动 SQL 改写
- 自动索引创建
- 自动参数调优

## 异常处理
- **部署模式不支持某视图**：依据官方文档确认视图在当前部署模式下的可用性，不支持时明确提示并跳过该维度，不假设一定可用。
- **视图 / 字段不存在**：本 Skill 已依据 YashanDB 官方文档固定使用官方确认字段，**不在执行流程中依赖 `DESC` 命令前置确认**（`DESC` 属于客户端表结构查看能力，不能假设平台数据库驱动 / Agent 执行器一定支持）。如某个小版本字段确有差异，查询失败时按异常处理回退：明确版本条件或回退到更小的、官方确认稳定的字段集合，不杜撰不存在的字段。
- **`V$SESSION.LAST_CALL_ET` 字段不存在**（版本 < 23.4.14）：回退使用 `EXEC_START_TIME`（TIMESTAMP 类型）进行辅助判断，不使用未经确认的计算语法。`LAST_CALL_ET` 仅作会话活跃持续时间辅助指标，不冒充当前 SQL 精确执行时长。
- **累计值无法直接转换为速率**：如需速率分析（QPS / TPS / 每秒等待），提示用户使用监控类 Skill 或 AWR 区间分析（`db-yashandb-diagnose-awr`），不在本 Skill 中使用 sleep / 延时采样方法伪造速率。`V$REDOSTAT` 的 `REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED` 本身为官方定义的速率字段，可直接展示但需标注窗口长度，不与累计值混淆。
- **单位混淆**：`V$SYSTEM_EVENT.TIME_WAITED` 为毫秒，`V$SYSTEM_WAIT_CLASS.TIME_WAITED` 为微秒，跨视图比较必须先换算，异常情况下若单位不确定则放弃跨视图比较，只单独展示。
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。

## 版本记录
- v1.1.0（2026-08-20）：准确性与可执行性修订。删除对 `DESC` 命令的运行时依赖，依据 YashanDB 官方文档直接使用官方确认字段编写只读 `SELECT`；补全 `V$INSTANCE` / `GV$INSTANCE` 数据库基本状态 SQL（`STATUS` / `VERSION` / `STARTUP_TIME` / `HOST_NAME` / `INSTANCE_NUMBER` / `INSTANCE_NAME` / `INSTANCE_ROLE` 及 `INST_ID` / `GROUP_ID` / `GROUP_NODE_ID`）；修正 `V$ / GV$ / DV$` 作用域说明（GV$ 单机等同 V$、共享集群汇聚所有实例、分布式 CN 节点汇聚所有节点而其他节点等同 V$、`GV$` 不允许与 `DV$` 关联、分布式环境下 `GV$` 不能与用户表关联）；将"部署模式判断"修正为"不同部署模式下的实例标识规则"，明确 `INSTANCE_NUMBER = 1` 本身不能证明为单机部署、部署模式来源于环境/拓扑/平台连接信息、不凭 `INSTANCE_NUMBER` 反推部署形态；补全 `V$SYSSTAT` / `V$SYSTEM_WAIT_CLASS` / `V$REDOSTAT` / `V$BUFFER_POOL_STATISTICS` / `V$VMSTAT` / `V$GLOBAL_MPOOL` / `V$OPEN_CURSOR` / `V$PLANCACHE` 官方字段并明确单位（`V$SYSTEM_WAIT_CLASS.TIME_WAITED` 微秒 vs `V$SYSTEM_EVENT.TIME_WAITED` 毫秒不可混用；`V$REDOSTAT` 区分近期速率字段与累计值字段；`V$BUFFER_POOL_STATISTICS` 无 Buffer Hit % 字段；`V$VMSTAT` 使用官方字段名 `SWAP_OUT_COUNT` / `CURR_SWAP_OUT` 不使用 "VM Swapped Out Blocks"）；修正 `V$SESSION.LAST_CALL_ET` 语义（23.4.14+ `STATUS=ACTIVE` 时表示"会话变为活跃状态以来经过的时间"，不无条件等同于"当前 SQL 已执行多久"，优先用 `EXEC_START_TIME` 判断）。
- v1.0.0（2026-08-20）：新建。YashanDB 综合性能诊断只读分析，单一职责，不执行任何变更。定位为"综合体检 + 瓶颈方向定位"，从数据库基本状态、系统级累计统计、等待事件、当前活跃会话、SQL 负载、Buffer Pool、VM、Redo/Checkpoint、内存池/游标/Plan Cache 等多维度只读采集当前状态，组合多维度证据识别当前主要性能瓶颈方向。严格区分 V$ / GV$ / DV$ 作用域，不把不同作用域数据直接相加。累计指标只描述累计状态、排名和相对占比，不伪造 QPS/TPS/每秒速率，不使用 sleep/延时采样方法。禁止单指标直接定根因，统一采用"事实证据 → 多维度关联 → 可能原因 → 待确认项 → 下一步专项诊断"。不替代慢查询深度诊断 / AWR 区间分析 / 死锁 trace 解析等专项 Skill，发现瓶颈方向后建议进入对应专项 Skill。
