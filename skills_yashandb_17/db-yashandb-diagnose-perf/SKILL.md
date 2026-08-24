---
name: "db-yashandb-diagnose-perf"
description: "YashanDB 综合性能诊断分析技能。核心能力：对当前数据库实例/集群进行综合体检式性能诊断，从数据库基本状态、系统级累计统计、等待事件、当前活跃会话、SQL 负载、Buffer Pool、VM、Redo/Checkpoint、内存池/游标/Plan Cache 等多个维度只读采集当前状态，组合多维度证据识别当前主要性能瓶颈方向，输出诊断结论、证据链与后续专项诊断方向建议。本 Skill 定位为综合体检 + 瓶颈方向定位，不替代慢查询深度诊断、AWR 区间分析、死锁 trace 解析等专项 Skill。适用场景：数据库整体性能体检、当前性能瓶颈方向定位、多维度证据关联分析、性能问题分诊到专项诊断方向。禁用场景：本技能严格只读（safe_level=query），不执行 DDL/DML、不 ALTER SYSTEM/SESSION、不 KILL SESSION、不 COMMIT/ROLLBACK、不修改任何数据库/内存/redo 参数、不清理共享池/Plan Cache、不刷新统计信息、不创建/删除索引、不自动调优、不自动生成 AWR、不自动获取 AUTOTRACE、不深度解析 deadlock trace、不自动 SQL 改写、不使用未经确认的 sleep/延时采样方法伪造速率。"
version: "v1.1.0"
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
    desc: "TOP N 数量（等待事件/SQL/会话等排名），默认 20"
  - name: "analysis_focus"
    type: "string"
    required: false
    default: "all"
    desc: "分析重点：all（综合）/ status（基本状态）/ wait_event（等待事件）/ session（会话）/ sql（SQL 负载）/ buffer_pool / vm / redo / memory（内存池/游标/Plan Cache）"
support_db: yashandb
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-20"
---

# YashanDB 综合性能诊断

本技能为严格只读的综合性能诊断分析技能，对 YashanDB 当前数据库实例/集群进行多维度性能体检，组合系统负载、等待事件、会话、SQL、Buffer Pool、VM、Redo、Plan Cache、内存池等维度的当前状态证据，识别当前主要性能瓶颈方向，输出诊断结论、证据链及后续专项诊断方向建议。本技能不执行任何会改变数据库或会话状态的操作。

> **定位说明**：
> - 本 Skill 为"综合体检 + 瓶颈方向定位"，不是某一个专项问题的深度诊断 Skill。
> - **不替代**慢查询深度诊断（`db-yashandb-diagnose-slow-query`）、AWR 区间分析（`db-yashandb-diagnose-awr`）、死锁 trace 解析（`db-yashandb-diagnose-deadlock`）等专项 Skill。
> - 发现具体瓶颈方向后，建议进入对应专项 Skill 做深度诊断。
> - 本 Skill 基于**当前时间点**的动态视图采集，反映的是实例启动以来的**累计统计**与**当前瞬时状态**，不等同于 AWR 快照区间差值。

---

## 核心能力
- **数据库基本状态确认**：查询 `V$DATABASE` / `V$INSTANCE` / `GV$INSTANCE` 确认版本、角色、实例/节点、启动时间、状态、实例角色，并结合已知部署模式选择合适的实例标识字段（见第三章）
- **系统级累计统计概览**：查询 `V$SYSSTAT`（官方字段：`STATISTIC#` / `NAME` / `CLASS` / `VALUE`）获取系统级累计统计，**明确 VALUE 为实例启动以来累计值，不直接称为当前 QPS/TPS**
- **等待事件分析**：查询 `V$SYSTEM_EVENT`（`TOTAL_WAITS` 累计等待次数、`TIME_WAITED` 累计等待时间单位毫秒、`AVERAGE_WAIT` 平均等待时间单位毫秒）与 `V$SYSTEM_WAIT_CLASS`（按类别汇总，官方字段含 `WAIT_CLASS` / `TOTAL_WAITS` / `TIME_WAITED` 等，**`TIME_WAITED` 单位：微秒**）分析主要等待类别与等待事件，**明确两者单位不同不可直接混用，累计统计不能冒充当前瞬时速率**
- **当前会话分析**：查询 `V$SESSION`（ACTIVE 会话 / 当前 SQL / WAIT_EVENT / WAIT_CLASS）与 `V$SESSION_WAIT`（当前等待，仅 SID + WAIT_EVENT 两字段）、`V$SESSION_EVENT`（会话级累计等待），`LAST_CALL_ET` 仅作为会话活跃持续时间辅助指标（不冒充当前 SQL 精确执行时长，优先用 `EXEC_START_TIME`），**只读分析，不 KILL**
- **SQL 负载定位**：查询 `V$SQLAREA` / `V$SQL` 按累计耗时 / 平均耗时 / 磁盘读 / 逻辑读 / 解析次数等维度识别高负载 SQL 候选，**这里只负责找到"值得深挖"的 SQL，具体执行计划与根因交给 `db-yashandb-diagnose-slow-query`**
- **Buffer Pool 分析**：查询 `V$BUFFER_POOL_STATISTICS`（官方字段：`ID` / `SIZE` / `NUM_TOTAL` / `NUM_RESIDENT` / `NUM_MAIN` / `NUM_AUXILLIARY` / `NUM_WRITE` / `NUM_TEMP`，**该视图本身无 Buffer Hit % 字段**），**不凭单一指标直接判定内存不足**
- **VM 分析**：查询 `V$VMSTAT`（官方字段：`SID` / `ALLOC_COUNT` / `OPEN_COUNT` / `CLOSE_COUNT` / `FREE_COUNT` / `SWAP_OUT_COUNT` / `SWAP_IN_COUNT` / `IO_WAIT_COUNT` / `EXTEND_COUNT` / `CURR_OPEN` / `CURR_CLOSE` / `CURR_SWAP_OUT`，区分累计值与当前值）
- **Redo / Checkpoint 分析**：查询 `V$REDOSTAT`（官方字段：`REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED` / `FREE_SPACE_SIZE` / `TOTAL_WRITE_SIZE` / `BATCH_COMMIT_DELAY`，**正确区分近期速率与累计值，不同字段单位不同**），**不把单一 redo 指标直接等同于磁盘瓶颈**
- **内存池 / 游标 / Plan Cache 分析**：查询 `V$GLOBAL_MPOOL`（`NAME` / `TOTAL_SIZE` / `USED_SIZE` / `FREE_SIZE` / `POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES`）/ `V$OPEN_CURSOR`（`SID` / `USER_NAME` / `STMT_ID` / `STATUS` / `PMEM_USED_SIZE` / `GMEM_USED_SIZE` / `SQL_ID`）/ `V$PLANCACHE`（`SQL_POOL_ID` / `SQL_PART_ID` / `MPOOL_NAME` / `LRU_COUNT` / `CREATE_TOTAL` / `REUSE_TOTAL` / `INVALIDATE_TOTAL` / `RECYCLE_TOTAL` / `CURR_ACTIVE` / `CURR_INACTIVE` / `CURR_INVALID` / `CURR_ACTIVE_BLOCKS` / `CURR_INACTIVE_BLOCKS` / `CURR_INVALID_BLOCKS`），**单一占用量不能直接等同于内存泄漏或 Plan Cache 异常**
- **综合证据链**：将等待事件 + SQL + 会话 + Buffer/VM + Redo 等多个维度组合判断，输出当前最值得关注的 1~3 个性能方向
- **部署模式适配**：依据官方语义区分 V$（当前实例节点）/ GV$（全局/实例维度，按部署形态不同语义有别）/ DV$（仅分布式部署汇聚），不把不同作用域数据直接相加

## 适用场景
- 数据库整体性能体检（综合巡检）
- 当前性能瓶颈方向定位（不知道瓶颈在哪，需多维度扫描）
- 多维度证据关联分析（等待事件 + SQL + 会话 + 资源组合判断）
- 性能问题分诊（识别后导向专项深度诊断 Skill）

## 禁用场景 / 安全边界
- **严格只读**：仅做查询与诊断，输出建议不执行变更
- 不执行 DDL / DML
- 不执行 `ALTER SYSTEM` / `ALTER SESSION`
- 不 KILL SESSION（不执行 `ALTER SYSTEM KILL SESSION` / `DISCONNECT SESSION`）
- 不执行 `COMMIT` / `ROLLBACK`
- 不修改数据库参数 / 内存参数 / redo 参数
- 不清理共享池 / Plan Cache
- 不刷新统计信息（不执行 `DBMS_STATS` 包相关过程）
- 不创建 / 删除索引
- 不自动调优、不自动修复
- **不自动生成 AWR 报告**（不调用 `DBMS_AWR.AWR_REPORT`）
- **不自动获取 AUTOTRACE**（不执行 `ALTER SESSION SET statistics_level` / `SET AUTOTRACE`）
- **不深度解析 deadlock trace**（交由 `db-yashandb-diagnose-deadlock`）
- **不自动 SQL 改写**
- **不使用未经规范确认的 sleep / 延时采样方法**伪造速率
- 不调用其它 Skill、仅按需手动触发，单次执行耗时 ≤3s

---

## 一、推理框架：综合性能诊断链

```
用户报告性能问题 / 需要整体性能体检
    |
    v
[1] 确认数据库基本状态与已知部署模式
    | V$DATABASE（DATABASE_ROLE）/ V$INSTANCE（STATUS/VERSION/STARTUP_TIME/HOST_NAME/INSTANCE_NUMBER/INSTANCE_NAME/INSTANCE_ROLE）
    | GV$INSTANCE（集群范围：INST_ID/GROUP_ID/GROUP_NODE_ID 等）
    | 确认版本、角色（PRIMARY/STANDBY）、实例/节点、启动时间、状态、实例角色
    | 部署模式来源于明确的环境/拓扑/平台连接信息，不凭 INSTANCE_NUMBER 反推
    | 在已知部署模式后，根据官方规则选择 INSTANCE_NUMBER 或 GROUP_ID/GROUP_NODE_ID
    | 依据部署模式选择 V$ / GV$ / DV$ 作用域（见第三章）
    v
[2] 系统级累计统计概览
    | V$SYSSTAT（官方字段 STATISTIC#/NAME/CLASS/VALUE）
    | 明确 VALUE 为实例启动以来累计值
    | 不把累计值直接称为"当前 QPS/TPS"
    | 如需速率变化，提示需要监控类 Skill 或已有监控数据
    v
[3] 等待事件分析
    | V$SYSTEM_EVENT（EVENT/WAIT_CLASS/TOTAL_WAITS/TIME_WAITED/AVERAGE_WAIT，TIME_WAITED 单位：毫秒）
    | V$SYSTEM_WAIT_CLASS（WAIT_CLASS/TOTAL_WAITS/TIME_WAITED 等，TIME_WAITED 单位：微秒）
    | 注意：两视图 TIME_WAITED 单位不同，不可直接混用数值比较
    | 分析主要等待类别与等待事件排名，累计统计不能冒充当前瞬时速率
    v
[4] 当前活跃会话分析
    | V$SESSION（ACTIVE 会话 / 当前 SQL / WAIT_EVENT / WAIT_CLASS）
    | V$SESSION_WAIT（当前等待，仅 SID + WAIT_EVENT）
    | V$SESSION_EVENT（会话级累计等待，TIME_WAITED 单位：毫秒）
    | LAST_CALL_ET 仅作会话活跃持续时间辅助（STATUS=ACTIVE 时表示会话变为活跃以来经过的时间）
    | 不冒充"当前 SQL 已执行多久"，优先展示 EXEC_START_TIME
    | 低版本回退 EXEC_START_TIME
    | 只读分析，不 KILL
    v
[5] SQL 负载定位
    | V$SQLAREA / V$SQL 按多维度排序（累计耗时/平均耗时/磁盘读/逻辑读/解析次数）
    | 这里只负责找到"值得深挖"的 SQL
    | 具体执行计划、AUTOTRACE、慢 SQL 根因交给 db-yashandb-diagnose-slow-query
    v
[6] Buffer Pool / VM / Redo / 内存池 / Plan Cache 分析
    | V$BUFFER_POOL_STATISTICS（ID/SIZE/NUM_TOTAL/NUM_RESIDENT/NUM_MAIN/NUM_AUXILLIARY/NUM_WRITE/NUM_TEMP，无 Buffer Hit % 字段）
    | V$VMSTAT（SWAP_OUT_COUNT/CURR_SWAP_OUT 等，区分累计与当前）
    | V$REDOSTAT（REDO_FLUSH_SPEED 近3秒速率 / CHECKPOINT_SPEED 近3秒速率 / AVR_CHECKPOINT_SPEED 近3000秒速率 / FREE_SPACE_SIZE 剩余空间 / TOTAL_WRITE_SIZE 启动以来累计）
    | V$GLOBAL_MPOOL / V$OPEN_CURSOR / V$PLANCACHE（官方字段直接查询）
    | 不凭单一命中率/占用率直接判定根因
    v
[7] 综合证据链与瓶颈方向定位
    | 将等待事件 + SQL + 会话 + Buffer/VM + Redo 等多维度组合判断
    | 输出当前最值得关注的 1~3 个性能方向
    | 每个结论对应证据，区分事实/推断/待确认
    v
[8] 输出诊断结论与专项方向建议
    | SQL 占用明显 → db-yashandb-diagnose-slow-query
    | 历史某时间段异常 → db-yashandb-diagnose-awr
    | 发现死锁线索 → db-yashandb-diagnose-deadlock
    | 参数/资源调优 → 参数调优类 Skill
```

---

## 二、累计指标特别要求（重要准确性约束）

> 本 Skill 的重要准确性要求：`V$SYSSTAT`、`V$SYSTEM_EVENT`、`V$SYSTEM_WAIT_CLASS` 等很多指标为**实例启动以来累计值**。注意 `V$REDOSTAT` 同时存在"近期速率"字段与"启动以来累计"字段，必须按字段语义区分，不得笼统称为"累计值"。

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

## 四、诊断查询参考（只读）

### 4.1 数据库基本状态

```sql
-- 数据库信息（DATABASE_ROLE 非 ROLE，值为 PRIMARY/STANDBY/LOGICAL STANDBY/CASCADE STANDBY）
SELECT DATABASE_ID, DATABASE_NAME, DATABASE_ROLE FROM V$DATABASE;
```

```sql
-- 实例信息（依据官方 V$INSTANCE 字段，本节点视图）
SELECT STATUS,
       VERSION,
       STARTUP_TIME,
       HOST_NAME,
       INSTANCE_NUMBER,
       INSTANCE_NAME,
       INSTANCE_ROLE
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

> **GV$ 结果解释（严格按官方语义）**：
> - 单机部署：`GV$` 等同 `V$`，结果只含本实例一行
> - 共享集群：`GV$` 汇聚所有实例，`INST_ID` 区分实例，每行对应一个实例
> - 分布式部署（CN 节点）：`GV$` 汇聚所有节点数据
> - 分布式部署（其他节点）：`GV$` 等同 `V$`，只含本节点
> - **不得将不同 `INST_ID` 的累计统计字段直接相加后称为"集群总等待/总耗时"**，应按节点分别展示
> - **分布式环境下 `GV$` 不能与用户表关联**，需要关联时改用 `DV$` 或在本 Skill 中先单独查询再人工比对

> **实例标识规则**（见第三章-1）：在已知部署模式后，按部署模式选择 `INSTANCE_NUMBER` 或 `GROUP_ID` / `GROUP_NODE_ID` 作为实例标识。**不得仅凭 `INSTANCE_NUMBER = 1` 反推为单机部署**。

### 4.2 系统级累计统计（V$SYSSTAT）

> **依据 YashanDB 官方文档**：`V$SYSSTAT` 记录当前实例所有会话统计项的累计值。字段为 `STATISTIC#` / `NAME` / `CLASS` / `VALUE`。
> - `VALUE` 为对应统计项的统计值；
> - 每个 `NAME` 的具体含义和量纲必须按官方统计项定义解释（可能为次数、时间、字节等不同量纲）；
> - **不同 `NAME` 的 `VALUE` 不得因数值大小直接横向比较或求和**（跨不同含义/量纲求和会得到无意义的"类别总负载"）；
> - **不得仅凭 `VALUE` 大小直接判断当前负载**；
> - 不直接称为"当前 QPS/TPS"，累计统计非瞬时速率。

```sql
-- 系统级累计统计查询（官方字段，按 CLASS / STATISTIC# 顺序展示，便于按类别浏览）
-- 注意：VALUE 为对应统计项的累计统计值，不同 NAME 量纲不同，不可直接横向比较或求和
SELECT STATISTIC#,
       NAME,
       CLASS,
       VALUE
FROM   V$SYSSTAT
ORDER BY CLASS, STATISTIC#;
```

> **诊断具体问题时**：应依据具体 `NAME` 选择相关统计项（如物理读次数、解析次数、CPU 时间等），不得跨不同含义/量纲直接求和比较或形成"VALUE Top 排名"。
>
> **累计值说明**：`V$SYSSTAT` 的 `VALUE` 为统计项累计统计。如需速率（每秒/每事务），需要两个时间点的差值或可靠基线，本 Skill 不使用 sleep/延时采样伪造速率。如需速率分析，提示用户使用监控类 Skill 或 AWR 区间分析（`db-yashandb-diagnose-awr`）。

### 4.3 等待事件分析

#### 4.3.1 系统级累计等待事件（V$SYSTEM_EVENT）

> **依据 YashanDB 官方文档**：`V$SYSTEM_EVENT` 提供系统级等待事件累计统计。字段语义与单位：
> - `TOTAL_WAITS`：累计等待次数
> - `TIME_WAITED`：累计等待时间，单位**毫秒**
> - `AVERAGE_WAIT`：平均等待时间，单位**毫秒**（平均指标，非累计值）
>
> 累计统计不能冒充当前瞬时速率。

```sql
-- TOP N 等待事件（按累计等待时间排序，TIME_WAITED 单位：毫秒）
-- 注意：为实例启动以来累计值，非当前瞬时速率
SELECT EVENT,
       WAIT_CLASS,
       TOTAL_WAITS,
       TIME_WAITED,
       AVERAGE_WAIT
FROM   V$SYSTEM_EVENT
ORDER BY TIME_WAITED DESC
FETCH FIRST :top_n ROWS ONLY;
```

#### 4.3.2 系统级等待类别汇总（V$SYSTEM_WAIT_CLASS）

> **依据 YashanDB 官方文档**：`V$SYSTEM_WAIT_CLASS` 官方字段为 `WAIT_CLASS_ID` / `WAIT_CLASS#` / `WAIT_CLASS` / `TOTAL_WAITS` / `TIME_WAITED` / `TOTAL_WAITS_FG` / `TIME_WAITED_FG`。
>
> **单位重要说明**：`V$SYSTEM_WAIT_CLASS.TIME_WAITED` 单位为**微秒**，而 `V$SYSTEM_EVENT.TIME_WAITED` 单位为**毫秒**。**两者单位不同，不得直接混用数值比较**，跨视图排序/比较时必须先做单位换算（1 毫秒 = 1000 微秒）。

```sql
-- 等待类别汇总查询（官方字段，TIME_WAITED 单位：微秒，注意与 V$SYSTEM_EVENT 不同）
SELECT WAIT_CLASS_ID,
       WAIT_CLASS#,
       WAIT_CLASS,
       TOTAL_WAITS,
       TIME_WAITED,
       TOTAL_WAITS_FG,
       TIME_WAITED_FG
FROM   V$SYSTEM_WAIT_CLASS
ORDER BY TIME_WAITED DESC;
```

```sql
-- 将 V$SYSTEM_WAIT_CLASS.TIME_WAITED 换算为毫秒后与 V$SYSTEM_EVENT 同口径对比
-- （避免单位混淆；仅做诊断展示，不做跨视图 JOIN）
SELECT WAIT_CLASS,
       TOTAL_WAITS,
       TIME_WAITED AS TIME_WAITED_US,
       ROUND(TIME_WAITED / 1000.0, 3) AS TIME_WAITED_MS,
       TOTAL_WAITS_FG,
       TIME_WAITED_FG AS TIME_WAITED_FG_US
FROM   V$SYSTEM_WAIT_CLASS
ORDER BY TIME_WAITED DESC;
```

#### 4.3.3 WAIT_CLASS 类别速查（依据官方文档 - 等待事件）

| WAIT_CLASS | 含义 | 综合诊断可能相关方向（参考，需结合场景确认） |
|------------|------|---------------|
| USER I/O | 用户线程 I/O | 可能存在大表全表扫描、回表过多、缺索引等 |
| SYSTEM I/O | 后台线程 I/O | 可能与 DBWR 刷盘、checkpoint 等后台活动相关 |
| CONCURRENCY | 内部资源竞争 | 可能存在 latch / spinlock 争用 |
| APPLICATION | 应用层等待 | 可能存在行锁等待 |
| COMMIT | 事务提交等待 | 可能与 redo 同步等待相关 |
| CONFIGURATION | 配置类等待 | 可能与 undo / redo / data buffer 配置相关 |
| NETWORK | 网络传输等待 | 可能与结果集较大导致网络传输慢相关 |
| CLUSTER | 集群等待 | 可能与跨节点交互相关 |
| DISTRIBUTED | 分布式等待 | 可能与 CN 等待 DN 应答相关 |
| IDLE | 空闲 | 通常非性能瓶颈，需结合会话状态确认 |
| OTHER | 其他 | 需结合具体事件确认 |

> **分布式集群部署**：可使用对应的 `DV$` 前缀视图（如 `DV$SYSTEM_EVENT`）查看所有节点信息，字段含义与 `V$` 视图一致。**不得把不同节点的累计值直接相加后称为"集群总等待"**，应按节点分别展示。

### 4.4 当前活跃会话分析

#### 4.4.1 当前 ACTIVE 会话（V$SESSION）

> **依据 YashanDB 官方文档**：`V$SESSION` 显示当前所有会话信息，自带 `WAIT_EVENT` 与 `WAIT_CLASS` 字段。

> **`LAST_CALL_ET` 语义重要说明（避免误用）**：
> - 在 YashanDB 23.4.14+ 中，当 `V$SESSION.STATUS = 'ACTIVE'` 时，`LAST_CALL_ET` 表示"会话变为活跃状态以来经过的时间"（单位：秒）。
> - **它不能无条件等同于"当前 SQL 已执行多久"**：会话进入活跃状态后可能执行多条 SQL，或等待资源、或处于网络交互，`LAST_CALL_ET` 反映的是"会话活跃持续时间"，不等于"当前 SQL 精确执行时长"。
> - 因此**不得输出**"`LAST_CALL_ET=120s`，所以当前 SQL 已运行 120 秒"这种确定性结论。
> - **判断当前 SQL 长时间执行，优先展示 `EXEC_START_TIME`**（当前 SQL 开始执行时间，TIMESTAMP 类型），再结合当前时间和 `LAST_CALL_ET` 做辅助判断。
> - `LAST_CALL_ET` 仅作为会话活跃持续时间辅助指标，不冒充 SQL 精确执行时长。

> **版本兼容说明**：
> - `V$SESSION.LAST_CALL_ET` 依据 YashanDB 官方 Release Notes，自 **23.4.14** 小版本起在 `V$SESSION` 中提供；更早的小版本可能不存在该字段。
> - 若当前实例版本低于 23.4.14 或字段不存在，应**保守回退**为基于 `EXEC_START_TIME`（当前 SQL 语句开始执行的时间，TIMESTAMP 类型）进行辅助判断，**不使用未经确认的时间计算语法**。

```sql
-- 当前 ACTIVE 会话（版本 >= 23.4.14，LAST_CALL_ET 仅作会话活跃持续时间辅助，不冒充 SQL 执行时长）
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
ORDER BY EXEC_START_TIME ASC;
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
ORDER BY EXEC_START_TIME ASC;
```

#### 4.4.2 当前会话等待事件（V$SESSION_WAIT）

> **依据 YashanDB 官方文档**：`V$SESSION_WAIT` 视图**仅包含两个字段**：`SID` 与 `WAIT_EVENT`。不存在 `EVENT` / `WAIT_CLASS` / `WAIT_TIME` / `STATE` / `P1` / `P2` / `P3` 等字段。等待类别请从 `V$SESSION.WAIT_CLASS` 获取。

```sql
-- V$SESSION_WAIT 实际字段（仅 SID + WAIT_EVENT）
SELECT SW.SID,
       SW.WAIT_EVENT,
       SE.WAIT_CLASS,
       SE.USERNAME,
       SE.SQL_ID,
       SE.STATUS,
       SE.EXEC_START_TIME
FROM   V$SESSION_WAIT SW
JOIN   V$SESSION SE ON SE.SID = SW.SID
WHERE  SE.STATUS = 'ACTIVE'
  AND  SE.TYPE = 'USER'
ORDER BY SE.EXEC_START_TIME ASC;
```

#### 4.4.3 会话级累计等待（V$SESSION_EVENT）

```sql
-- 按会话累计的等待事件统计（TIME_WAITED 单位：毫秒）
SELECT SE.SID,
       SE.EVENT,
       SE.WAIT_CLASS,
       SE.TOTAL_WAITS,
       SE.TIME_WAITED,
       SE.AVERAGE_WAIT
FROM   V$SESSION_EVENT SE
WHERE  SE.SID IN (
  SELECT SID FROM V$SESSION WHERE STATUS = 'ACTIVE' AND TYPE = 'USER'
)
ORDER BY SE.TIME_WAITED DESC;
```

### 4.5 SQL 负载定位

> **依据 YashanDB 官方文档**：`V$SQLAREA` 提供 SQL 共享区统计信息，`ELAPSED_TIME` 单位为微秒。

```sql
-- 累计耗时 TOP N（按 ELAPSED_TIME 总耗时，单位：微秒）
SELECT SQL_ID,
       SQL_TEXT,
       EXECUTIONS,
       ELAPSED_TIME,
       CPU_TIME,
       DISK_READS,
       BUFFER_GETS,
       PARSE_CALLS,
       FETCHES
FROM   V$SQLAREA
WHERE  EXECUTIONS > 0
ORDER BY ELAPSED_TIME DESC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 平均耗时 TOP N（按 ELAPSED_TIME / EXECUTIONS 排序，注意与"累计耗时"区分）
SELECT SQL_ID,
       SQL_TEXT,
       EXECUTIONS,
       ELAPSED_TIME,
       ROUND(ELAPSED_TIME / NULLIF(EXECUTIONS, 0), 2) AS AVG_ELAPSED_US,
       CPU_TIME,
       DISK_READS,
       BUFFER_GETS,
       PARSE_CALLS
FROM   V$SQLAREA
WHERE  EXECUTIONS > 0
ORDER BY ELAPSED_TIME / NULLIF(EXECUTIONS, 0) DESC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 高磁盘读 SQL（I/O 密集型）
SELECT SQL_ID, SQL_TEXT, DISK_READS, BUFFER_GETS, EXECUTIONS, ELAPSED_TIME
FROM   V$SQLAREA
ORDER BY DISK_READS DESC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 高逻辑读 SQL（可能存在全表扫描 / 缺索引，需结合执行计划确认）
SELECT SQL_ID, SQL_TEXT, BUFFER_GETS, DISK_READS, EXECUTIONS, ELAPSED_TIME
FROM   V$SQLAREA
ORDER BY BUFFER_GETS DESC
FETCH FIRST :top_n ROWS ONLY;
```

```sql
-- 高解析次数 SQL（解析频率较高 / 游标复用可能不足，需结合 LOADS / VERSION_COUNT / INVALIDATIONS 判断）
SELECT SQL_ID,
       SQL_TEXT,
       PARSE_CALLS,
       EXECUTIONS,
       LOADS,
       VERSION_COUNT,
       INVALIDATIONS,
       ELAPSED_TIME
FROM   V$SQLAREA
WHERE  PARSE_CALLS > 0
ORDER BY PARSE_CALLS DESC
FETCH FIRST :top_n ROWS ONLY;
```

> **职责边界**：本 Skill 只负责找到"值得深挖"的 SQL 候选。具体执行计划分析（`V$SQL_PLAN`）、`EXPLAIN` 预估计划、AUTOTRACE 报告解读、慢 SQL 根因诊断交给 `db-yashandb-diagnose-slow-query`。

### 4.6 Buffer Pool 分析

> **依据 YashanDB 官方文档**：`V$BUFFER_POOL_STATISTICS` 官方字段为 `ID` / `SIZE` / `NUM_TOTAL` / `NUM_RESIDENT` / `NUM_MAIN` / `NUM_AUXILLIARY` / `NUM_WRITE` / `NUM_TEMP`。**该视图本身没有 Buffer Hit % 字段**，如果诊断中引用 Buffer Hit，必须明确它来自其他已确认统计来源（如 `V$SYSSTAT` 中相关统计项按 `NAME` 匹配），**不得写成好像由 `V$BUFFER_POOL_STATISTICS` 直接返回命中率**。

```sql
-- Buffer Pool 统计查询（官方字段，无需 DESC 前置）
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

> **诊断原则**：不凭单一指标直接判定内存不足。如果引用 Buffer Hit（来自其他统计来源），偏低可能与物理读高相关，需结合 SQL 排名、等待事件（USER I/O）、对象热点等综合判断，不能单独据百分比判定缓存不足。

### 4.7 VM 分析

> **依据 YashanDB 官方文档**：`V$VMSTAT` 官方字段为 `SID` / `ALLOC_COUNT` / `OPEN_COUNT` / `CLOSE_COUNT` / `FREE_COUNT` / `SWAP_OUT_COUNT` / `SWAP_IN_COUNT` / `IO_WAIT_COUNT` / `EXTEND_COUNT` / `CURR_OPEN` / `CURR_CLOSE` / `CURR_SWAP_OUT`。
> - **不使用来源不明的 "VM Swapped Out Blocks" 作为 `V$VMSTAT` 字段名**。
> - 应使用官方字段 `SWAP_OUT_COUNT`（累计换出次数）/ `CURR_SWAP_OUT`（当前换出值）等，并区分累计值与当前值。

```sql
-- VM Pool 统计查询（官方字段，区分累计值与当前值）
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

> **诊断原则**：`SWAP_OUT_COUNT` / `CURR_SWAP_OUT` 偏高可能提示 VM 不足，需结合参数调优类 Skill 进一步确认，不能单凭单一指标判定。

### 4.8 Redo / Checkpoint 分析

> **依据 YashanDB 官方文档**：`V$REDOSTAT` 官方字段至少包括 `REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED` / `FREE_SPACE_SIZE` / `TOTAL_WRITE_SIZE` / `BATCH_COMMIT_DELAY`。
>
> **字段语义与单位（严格按官方定义，不混淆）**：
> - `REDO_FLUSH_SPEED`：最近 3 秒平均 redo 刷盘速度，**KB/s**（近期速率字段，非累计值）
> - `CHECKPOINT_SPEED`：最近 3 秒平均 checkpoint 推进速度，**KB/s**（近期速率字段，非累计值）
> - `AVR_CHECKPOINT_SPEED`：最近 3000 秒平均速度，**KB/s**（长窗口速率字段，非累计值）
> - `FREE_SPACE_SIZE`：redo 剩余空间，**字节**（当前状态字段）
> - `TOTAL_WRITE_SIZE`：数据库启动以来 redo 写入总大小，**字节**（启动以来累计值）
> - `BATCH_COMMIT_DELAY`：当 `COMMIT_LOGGING=BATCH` 时，事务提交到触发 redo 刷盘的延迟时间，单位**微秒（us）**
>
> **重要**：**不得把 `V$REDOSTAT` 所有字段都称为"实例启动以来累计值"**。`REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED` 本身为速率字段，可直接展示但需按官方语义标注窗口长度，不得与 `TOTAL_WRITE_SIZE` 累计值混淆。

```sql
-- Redo / Checkpoint 统计查询（官方字段，单位见上方说明）
SELECT REDO_FLUSH_SPEED,
       CHECKPOINT_SPEED,
       AVR_CHECKPOINT_SPEED,
       FREE_SPACE_SIZE,
       TOTAL_WRITE_SIZE,
       BATCH_COMMIT_DELAY
FROM   V$REDOSTAT;
```

> **诊断原则**：不把单一 redo 指标直接等同于磁盘瓶颈。Redo 等待高需结合 `SYSTEM I/O` 等待、磁盘 I/O 吞吐、checkpoint 推进（`CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED`）、`FREE_SPACE_SIZE` 剩余空间等综合判断。

### 4.9 内存池 / 游标 / Plan Cache 分析

> **依据 YashanDB 官方文档**：以下视图均有官方字段定义，**不使用 `SELECT *` + `DESC`**，只选取真正服务于综合诊断的少量官方字段。

#### 4.9.1 V$GLOBAL_MPOOL

> 官方字段：`NAME` / `TOTAL_SIZE` / `USED_SIZE` / `FREE_SIZE` / `POOL_EXTEND_TIMES` / `POOL_RECYCLE_TIMES`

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

#### 4.9.2 V$OPEN_CURSOR

> 官方字段：`SID` / `USER_NAME` / `STMT_ID` / `STATUS` / `PMEM_USED_SIZE` / `GMEM_USED_SIZE` / `SQL_ID`

```sql
-- 打开游标统计查询（官方字段，可按 PMEM/GMEM USED 排序定位占用较高的会话）
SELECT SID,
       USER_NAME,
       STMT_ID,
       STATUS,
       PMEM_USED_SIZE,
       GMEM_USED_SIZE,
       SQL_ID
FROM   V$OPEN_CURSOR
ORDER BY GMEM_USED_SIZE DESC
FETCH FIRST :top_n ROWS ONLY;
```

#### 4.9.3 V$PLANCACHE

> 官方字段：`SQL_POOL_ID` / `SQL_PART_ID` / `MPOOL_NAME` / `LRU_COUNT` / `CREATE_TOTAL` / `REUSE_TOTAL` / `INVALIDATE_TOTAL` / `RECYCLE_TOTAL` / `CURR_ACTIVE` / `CURR_INACTIVE` / `CURR_INVALID` / `CURR_ACTIVE_BLOCKS` / `CURR_INACTIVE_BLOCKS` / `CURR_INVALID_BLOCKS`

```sql
-- Plan Cache 统计查询（官方字段）
SELECT SQL_POOL_ID,
       SQL_PART_ID,
       MPOOL_NAME,
       LRU_COUNT,
       CREATE_TOTAL,
       REUSE_TOTAL,
       INVALIDATE_TOTAL,
       RECYCLE_TOTAL,
       CURR_ACTIVE,
       CURR_INACTIVE,
       CURR_INVALID,
       CURR_ACTIVE_BLOCKS,
       CURR_INACTIVE_BLOCKS,
       CURR_INVALID_BLOCKS
FROM   V$PLANCACHE
ORDER BY CURR_ACTIVE_BLOCKS DESC
FETCH FIRST :top_n ROWS ONLY;
```

> **诊断原则**：单一占用量不能直接等同于内存泄漏或 Plan Cache 异常。Plan Cache 占用高需结合游标使用、解析频率、版本数（`V$SQLAREA.LOADS` / `VERSION_COUNT`）、`INVALIDATE_TOTAL` / `RECYCLE_TOTAL` 等综合判断。

---

## 五、综合证据链与瓶颈方向定位

> **诊断原则**：禁止单指标直接定根因。统一采用：事实证据 → 多维度关联 → 可能原因 → 待确认项 → 下一步专项诊断。

### 5.1 常见误判警示

| 单一指标 | 不直接等同于 | 需结合的其他证据 |
|---------|------------|----------------|
| USER I/O 高 | 一定缺索引 | SQL 排名、对象热点、物理读、表规模、返回比例 |
| DB CPU 高 | 一定 CPU 瓶颈 | DB Time 占比、Top SQL CPU Time、解析开销、AAS |
| Buffer Hit 较低 | 一定内存不足 | 物理读、SQL 排名、对象热点、历史基线 |
| Redo 等待高 | 一定磁盘故障 | SYSTEM I/O 等待、磁盘吞吐、checkpoint 推进 |
| 某 SQL 累计耗时最高 | 一定是最慢的单次 SQL | 执行次数、平均耗时、返回行数 |
| Plan Cache 占用高 | 一定存在泄漏 | 游标使用、解析频率、版本数、历史基线 |

### 5.2 综合瓶颈候选方向

将以下多个维度的证据组合判断，输出当前最值得关注的 1~3 个性能方向：

| 瓶颈方向 | 需组合的证据维度 | 下一步专项诊断 |
|---------|---------------|--------------|
| I/O 可能存在瓶颈 | USER I/O 等待占比偏高 + 高磁盘读 SQL + Buffer Hit 偏低 + 物理读相关等待事件（需综合确认） | 慢查询诊断 / 索引设计 / 缓存调优 |
| 可能存在全表扫描 | 高逻辑读 SQL + 高磁盘读 SQL + USER I/O 等待 + scan rows 相关统计（需综合确认） | `db-yashandb-diagnose-slow-query` |
| CPU 负载可能较高 | DB CPU 相关统计偏高 + CPU Time 高的 SQL + 解析次数偏高（需结合基线） | 慢查询诊断 / 参数调优 |
| 锁争用可能存在 | CONCURRENCY / APPLICATION 类等待占比偏高 + 活跃会话等待行锁事件（需综合确认） | `db-yashandb-diagnose-deadlock`（若发现死锁线索） |
| 内存可能不足 | VM `SWAP_OUT_COUNT` / `CURR_SWAP_OUT` 偏高 + Buffer Hit 偏低 + 内存池占用偏高（需综合确认，不能单凭单一指标） | 参数调优类 Skill |
| Redo / Checkpoint 可能存在压力 | COMMIT / SYSTEM I/O 类等待偏高 + Redo 相关统计偏高（需综合确认） | 参数调优类 Skill |
| 解析开销可能较高 | Parses 偏高 + Hard parses 偏高 + 高解析次数 SQL + Plan Cache 相关指标（需结合基线） | 参数调优类 Skill |
| 集群全局缓存开销可能较高 | CLUSTER 类等待占比偏高 + 集群相关统计偏高（需综合确认，仅集群环境） | 参数调优类 Skill |

### 5.3 与其他 Skill 的职责边界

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

---

## 六、诊断结论与优化建议（参考，不执行）

> **诊断原则**：所有"高 / 偏低"判断均需与历史基线、相邻快照或业务正常时段比较后再判断是否明显升高或偏离；统一使用"可能 / 需结合 / 需进一步确认"等基于证据的表述，不将单一指标直接等同于根因。

| 诊断结论 | 关键证据 | 下一步专项诊断 |
|---------|---------|--------------|
| I/O 可能存在瓶颈 | USER I/O 等待占比偏高 + 高磁盘读 SQL + Buffer Hit 偏低（需综合确认） | `db-yashandb-diagnose-slow-query` / 索引设计类 Skill |
| 可能存在全表扫描 | 高逻辑读 SQL + 高磁盘读 SQL + USER I/O 等待（需结合执行计划确认） | `db-yashandb-diagnose-slow-query` |
| CPU 负载可能较高 | DB CPU 相关统计偏高 + CPU Time 高的 SQL + 解析开销（需结合基线） | `db-yashandb-diagnose-slow-query` / 参数调优类 Skill |
| 锁争用可能存在 | CONCURRENCY / APPLICATION 类等待偏高 + 行锁等待会话（需综合确认） | `db-yashandb-diagnose-deadlock`（若发现死锁线索） |
| 内存可能不足 | VM `SWAP_OUT_COUNT` / `CURR_SWAP_OUT` 偏高 + Buffer Hit 偏低 + 内存池占用偏高（需综合确认） | 参数调优类 Skill |
| Redo / Checkpoint 可能存在压力 | COMMIT / SYSTEM I/O 类等待偏高 + Redo 相关统计偏高（需综合确认） | 参数调优类 Skill |
| 解析开销可能较高 | Parses 偏高 + Hard parses 偏高 + 高解析次数 SQL（需结合基线） | 参数调优类 Skill |

---

## 异常处理
- **部署模式不支持某视图**：依据官方文档确认视图在当前部署模式下的可用性，不支持时明确提示并跳过该维度，不假设一定可用。
- **视图 / 字段不存在**：本 Skill 已依据 YashanDB 官方文档固定使用官方确认字段，**不在执行流程中依赖 `DESC` 命令前置确认**（`DESC` 属于客户端表结构查看能力，不能假设平台数据库驱动 / Agent 执行器一定支持）。如某个小版本字段确有差异，查询失败时按异常处理回退：明确版本条件或回退到更小的、官方确认稳定的字段集合，不杜撰不存在的字段。
- **`V$SESSION.LAST_CALL_ET` 字段不存在**（版本 < 23.4.14）：回退使用 `EXEC_START_TIME`（TIMESTAMP 类型）进行辅助判断，不使用未经确认的计算语法。`LAST_CALL_ET` 仅作会话活跃持续时间辅助指标，不冒充当前 SQL 精确执行时长。
- **累计值无法直接转换为速率**：如需速率分析（QPS / TPS / 每秒等待），提示用户使用监控类 Skill 或 AWR 区间分析（`db-yashandb-diagnose-awr`），不在本 Skill 中使用 sleep / 延时采样方法伪造速率。`V$REDOSTAT` 的 `REDO_FLUSH_SPEED` / `CHECKPOINT_SPEED` / `AVR_CHECKPOINT_SPEED` 本身为官方定义的速率字段，可直接展示但需标注窗口长度，不与累计值混淆。
- **单位混淆**：`V$SYSTEM_EVENT.TIME_WAITED` 为毫秒，`V$SYSTEM_WAIT_CLASS.TIME_WAITED` 为微秒，跨视图比较必须先换算，异常情况下若单位不确定则放弃跨视图比较，只单独展示。
- **单条查询失败不影响整体**：标记该维度异常后继续其余查询。
- **实例连接失败**：返回明确连接错误信息，不输出数据库原始异常堆栈。
- 本技能仅做只读查询与诊断，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出：数据库 / 部署模式信息、当前诊断数据范围（当前时间点累计统计 + 瞬时状态，非 AWR 区间差值）、系统统计概览（累计值标注）、Top 等待类别 / 等待事件（累计值标注）、活跃会话、高负载 SQL 候选（多维度排名）、Buffer Pool、VM、Redo / Checkpoint、内存池 / 游标 / Plan Cache、综合瓶颈候选 Top 1~3（每个结论对应证据，区分事实 / 推断 / 待确认）、推断与待确认事项、推荐进入的下一专项 Skill，全程不执行任何变更操作。
