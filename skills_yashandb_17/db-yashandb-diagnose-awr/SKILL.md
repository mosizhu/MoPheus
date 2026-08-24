---
name: "db-yashandb-diagnose-awr"
description: "YashanDB AWR 性能报告诊断分析技能。核心能力：以用户已提供的 AWR 报告内容作为完整区间分析的主要输入（基于性能快照差值，覆盖 Load Profile / DB Time / DB CPU / Top Foreground Events / Wait Classes / SQL 排名 / I/O / Memory / Segment Statistics / YAC Statistics 等章节）；当用户仅提供快照ID时，从 WRM$_SNAPSHOT 只读验证快照是否存在、时间窗口、数据库/实例标识、STARTUP_TIME 是否一致等元信息，并可在目标版本确认可用时以 DBA_HIST_SQLTEXT / DBA_HIST_SQLSTAT / DBA_HIST_SQL_PLAN 等历史视图作为部分历史 SQL 诊断补充；V$SYSTEM_EVENT / V$SYSSTAT 等当前动态视图仅作为当前状态补充，不得伪装成两个快照区间的差值；识别数据库负载、等待事件、SQL、I/O、内存、对象热点等性能问题，输出诊断结论与优化方向建议。若用户需要完整 AWR 区间分析而未提供报告，提示由具备权限的 DBA/运维人员手动调用 DBMS_AWR.AWR_REPORT 生成报告后再交由本 Skill 分析，本 Skill 本身不自动调用该存储过程。适用场景：AWR 报告解读、快照区间性能问题事后分析、数据库负载与瓶颈定位。禁用场景：本技能严格只读，不执行 CREATE_SNAPSHOT / CLEAN_SNAPSHOT / DROP_SNAPSHOT_RANGE / MODIFY_SNAPSHOT_SETTINGS，不自动调用 DBMS_AWR.AWR_REPORT 生成报告，不修改快照保留策略与采集间隔，不删除历史快照，不执行 DDL / DML，不自动调优，不做 ASH 专项分析，不把当前累计 V$ 指标冒充快照区间差值。"
version: "v1.1.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "YashanDB 实例地址（host:port）"
  - name: "awr_report_text"
    type: "string"
    required: false
    default: ""
    desc: "用户已自行获取的 AWR 报告文本内容（HTML 或纯文本，可选，本 Skill 负责解读分析，不自动调用 DBMS_AWR.AWR_REPORT 生成报告）"
  - name: "begin_snap_id"
    type: "integer"
    required: false
    default: 0
    desc: "起始快照ID（可选，用于只读验证快照是否存在、时间窗口、数据库/实例标识、STARTUP_TIME 是否一致等元信息；仅凭快照ID无法还原完整 AWR 区间数据，完整分析需以 awr_report_text 为主要输入）"
  - name: "end_snap_id"
    type: "integer"
    required: false
    default: 0
    desc: "终止快照ID（可选，用于只读验证快照是否存在、时间窗口、数据库/实例标识、STARTUP_TIME 是否一致等元信息；仅凭快照ID无法还原完整 AWR 区间数据，完整分析需以 awr_report_text 为主要输入）"
  - name: "dbid"
    type: "integer"
    required: false
    default: 0
    desc: "性能数据来源数据库ID（数值语义，可选，对应 WRM$_SNAPSHOT.SRC_DBID；DBMS_AWR.AWR_REPORT 的 l_dbid 形参即对应 SRC_DBID。注意 WRM$_SNAPSHOT.DBID 为保存快照信息的数据库ID，与 SRC_DBID 语义不同，本参数取 SRC_DBID 语义）"
  - name: "analysis_focus"
    type: "string"
    required: false
    default: "all"
    desc: "分析重点：load_profile（负载概览）/ wait_events（等待事件）/ top_sql（SQL 排名）/ io（I/O）/ memory（内存）/ segment（对象热点）/ all（全部分析）"
support_db: yashandb
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-20"
---

# YashanDB AWR 性能报告诊断

本技能为严格只读的诊断分析技能，基于 YashanDB AWR（Automatic Workload Repository）性能报告内容或已存在的快照数据，分析数据库负载、等待事件、SQL、I/O、内存、对象热点等性能问题，输出诊断结论与优化方向建议。本技能不执行任何会改变数据库或快照状态的操作。

> **关键安全说明**：
> - YashanDB AWR 性能报告基于性能快照（WRM$_SNAPSHOT），由 `DBMS_AWR.AWR_REPORT` 存储过程生成；`DBMS_AWR.AWR_REPORT` 的 `l_dbid` 形参对应 `WRM$_SNAPSHOT.SRC_DBID`（性能数据来源数据库ID），与 `WRM$_SNAPSHOT.DBID`（保存快照信息的数据库ID）语义不同，不混淆。
> - 本技能 `safe_level = query`，**不自动调用 `DBMS_AWR.AWR_REPORT`**（调用存储过程生成报告属于执行 PL/SQL 动作，不作为严格只读 Skill 的自动步骤）。
> - 优先设计为：**以用户已提供的 AWR 报告内容作为完整区间分析的主要输入**；若用户仅提供快照ID，则从 `WRM$_SNAPSHOT` 只读验证快照元信息（是否存在 / 时间窗口 / 数据库实例标识 / STARTUP_TIME 是否一致等），**不声称仅凭快照ID即可还原完整 AWR 区间数据**；`V$SYSTEM_EVENT` / `V$SYSSTAT` 等当前动态视图仅作当前状态补充，**不得伪装成两个快照区间的差值**。
> - 本技能职责为"AWR 报告分析"，**不做 ASH 报告分析**（ASH 由 `DBMS_WORKLOAD_REPOSITORY.ASH_REPORT_HTML / ASH_REPORT_TEXT` 生成，属于独立 Skill 职责）。

---

## 核心能力
- **解读用户已提供的 AWR 报告内容（完整区间分析的主要输入）**：覆盖 Information / Load Profile / Report Summary（Top Foreground Events、Wait Classes、SGA Memory、Instance Efficiency、Execute Statistics）/ SQL Statistics / Memory Statistics / Lock Statistics / Segment Statistics / YAC Statistics 等章节
- **从已存在的快照元信息只读验证**：查询 `WRM$_SNAPSHOT` 获取快照元信息（SNAP_ID / DBID / SRC_DBID / INSTANCE_NUMBER / 时间区间 / DATABASE_ROLE / GROUP_ID / GROUP_NODE_ID / STARTUP_TIME 等），仅用于验证快照是否存在、时间窗口、数据库/实例标识、STARTUP_TIME 是否一致等，**不声称仅凭快照ID即可还原完整 AWR 区间数据**
- **目标版本确认可用时的历史视图补充**：若目标版本支持且已通过官方文档 / 目标实例确认 `DBA_HIST_SQLTEXT` / `DBA_HIST_SQLSTAT` / `DBA_HIST_SQL_PLAN` 等历史视图可用，可作为部分历史 SQL 诊断补充（使用前以 `DESC` 确认字段结构与可用性，不杜撰不存在的字段）
- **从只读系统视图补充当前状态**：查询 `V$DATABASE` / `V$INSTANCE` / `GV$INSTANCE` 等视图确认数据库与实例标识，查询 `V$SYSTEM_EVENT` / `V$SYSSTAT` 等只读视图补充**当前**系统级性能状态——仅作当前状态补充，**不得伪装成两个快照区间的差值**
- **识别性能问题并综合诊断**：基于报告中的 Load Profile、DB Time / DB CPU、Top Foreground Events、Wait Classes、SQL 排名、I/O、Memory、Segment Statistics 等多维度证据综合判断，输出诊断结论与优化方向建议（不执行任何变更）
- **处理部署模式差异**：依据官方文档区分单机 / 共享集群 / 分布式集群 / 存算一体分布式集群部署下的实例标识与报告章节可用性差异

## 适用场景
- 用户提供 AWR 报告文本，需解读分析数据库负载与性能瓶颈（**主要场景**）
- 基于已存在快照ID的事后性能问题分析：先只读验证快照元信息，若需完整区间分析而未提供报告，提示由具备权限的 DBA/运维人员手动调用 `DBMS_AWR.AWR_REPORT` 生成报告后再交由本 Skill 分析
- 数据库负载概览（Load Profile / DB Time / DB CPU / AAS）评估
- 等待事件（Top Foreground Events / Wait Classes）热点定位
- TOP SQL（按 Elapsed Time / CPU Time / User I/O / Gets / Reads / Executions / Parse Calls / Sharable Memory 排名）识别
- I/O、内存（VM / SGA）、对象热点（Segment Statistics）分析
- 共享集群环境下的 YAC / Global Cache 性能分析

## 禁用场景 / 安全边界
- **严格只读**：仅做查询与诊断，输出建议不执行变更
- **不自动调用 `DBMS_AWR.AWR_REPORT`**（调用存储过程生成报告，不作为只读 Skill 的自动步骤）
- **不执行 `DBMS_AWR.CREATE_SNAPSHOT`**（会产生新的快照记录）
- **不执行 `DBMS_AWR.CLEAN_SNAPSHOT`**（会删除历史快照数据）
- **不执行 `DBMS_AWR.DROP_SNAPSHOT_RANGE`**（会删除历史快照数据）
- **不执行 `DBMS_AWR.MODIFY_SNAPSHOT_SETTINGS`**（会修改快照保留策略与采集间隔）
- 不修改数据库参数、不修改快照保留策略、不修改快照采集间隔
- 不删除历史快照、不执行 DDL / DML
- 不执行自动调优、不自动修复
- 不做 ASH 专项分析（ASH 报告由 `DBMS_WORKLOAD_REPOSITORY` 生成，属于独立 Skill 职责；如引用 ASH 仅作补充诊断信息，不得把 ASH 当成 AWR）
- 不调用其它 Skill、仅按需手动触发，单次执行耗时 ≤3s

---

## 一、推理框架：AWR 报告诊断链

```
用户提供 AWR 报告 / 报告性能问题
    |
    v
[1] 确认输入来源（分级处理）
    | 路径 A（主要）：用户提供 awr_report_text（AWR 报告文本） → 直接解读报告章节，进行完整区间分析
    | 路径 B（辅助）：用户提供 begin_snap_id / end_snap_id 但未提供报告文本
    |   → 仅从 WRM$_SNAPSHOT 只读验证快照元信息（是否存在 / 时间窗口 / DBID / SRC_DBID /
    |     INSTANCE_NUMBER / STARTUP_TIME 是否一致等），不声称可还原完整 AWR 区间数据
    |   → 若目标版本确认 DBA_HIST_SQLTEXT / DBA_HIST_SQLSTAT / DBA_HIST_SQL_PLAN 可用，
    |     可作为部分历史 SQL 诊断补充
    |   → V$SYSTEM_EVENT / V$SYSSTAT 等仅作当前状态补充，不得伪装成快照区间差值
    |   → 如需完整 AWR 区间分析而未提供报告，提示由具备权限的 DBA/运维人员手动调用
    |     DBMS_AWR.AWR_REPORT 生成报告后再交由本 Skill 分析（本 Skill 本身不自动调用该存储过程）
    | 两者皆无 → 提示用户提供 AWR 报告或快照ID，不自动生成报告
    v
[2] 确认部署模式与实例标识（依据官方文档）
    | 单机部署：INSTANCE_NUMBER = 1
    | 共享集群 / 分布式集群：INSTANCE_NUMBER 取自 GV$INSTANCE.INSTANCE_NUMBER
    | 存算一体分布式集群：取 GV$INSTANCE.GROUP_ID 与 GROUP_NODE_ID 拼接（形如 '3-1'）
    v
[3] 解读报告章节（按 analysis_focus 聚焦或全部分析）
    | Information（Database / Host / Snapshot）→ 确认报告覆盖时间窗口与实例
    | Load Profile → 评估负载水平（DB Time / DB CPU / Redo / Logical read / Physical read/write 等）
    |   - 计算 AAS ≈ DB Time / Elapsed，与 CPU 数比较评估平均活跃并发
    |   - AAS 高于 CPU 数只说明平均活跃并发超过 CPU 数，不单独证明 CPU 已成为瓶颈
    | Report Summary
    |   - Top 10 Foreground Events by Total Wait Time → 等待事件热点
    |   - Wait Classes by Total Wait Time → 等待类别热点
    |   - SGA Memory Summary → 全局内存
    |   - Instance Efficiency Percentages → 命中率（Buffer Hit % / Soft Parse % / Redo NoWait %）
    |     （注：该章节标注 Target 100% 为参考目标，不能单独据此判定缓存不足）
    |   - Execute Statistics → 解析与执行次数
    | SQL Statistics → TOP SQL 排名（8 个维度）
    | Memory Statistics → VM 使用情况（仅 HEAP 表）
    | Lock Statistics → spinlock 等锁争用
    | Segment Statistics → 对象热点（需同时确认版本支持 + 部署模式为单机或共享集群）
    | YAC Statistics → 集群全局缓存统计（仅共享集群环境生成）
    v
[4] 综合判断瓶颈（基于证据 + 基线，避免绝对化结论）
    | - 所有"高 / 偏低"判断需与历史基线、相邻快照或业务正常时段比较后再判断是否明显升高
    | DB CPU 高 → 不直接等同于 CPU 瓶颈，需结合 DB Time 占比、Top SQL CPU Time、解析开销等
    | USER I/O 高 → 不直接等同于缺索引，需结合 SQL 排名、Segment Statistics、Physical Read 等综合判断
    | Physical Read 高 → 不直接等同于磁盘故障，需结合 Buffer Hit %、I/O 请求次数、热点对象等
    | Top SQL 耗时高 → 不直接等同于 SQL 写法错误，需结合执行计划、逻辑读、返回行数等
    | 某等待事件高 → 必须结合 DB Time、等待占比、SQL、I/O、对象热点等证据综合判断
    v
[5] 输出诊断结论与优化方向（参考，不执行）
    | SQL 优化 → 交由慢查询诊断 / SQL 改写类 Skill
    | 索引设计 → 交由索引设计类 Skill
    | 参数调优 → 交由参数调优类 Skill
    | 统计刷新 → 交由统计刷新类 Skill
    | 快照策略调整 → 提示用户由具备权限的运维人员处理
```

---

## 二、快照信息读取（只读，仅验证元信息）

仅从 `WRM$_SNAPSHOT` 表读取已存在的快照**元信息**（用于验证快照是否存在、时间窗口、数据库/实例标识、STARTUP_TIME 是否一致等），不创建 / 删除 / 修改快照。

> **关键定位说明**：`WRM$_SNAPSHOT` 主要用于记录快照元信息，**不能仅凭该表和当前 `V$SYSTEM_EVENT` / `V$SYSSTAT` 还原完整的两个快照区间 AWR 数据**。完整区间分析需以 `awr_report_text` 为主要输入。若目标版本支持且已通过官方文档 / 目标实例确认 `DBA_HIST_SQLTEXT` / `DBA_HIST_SQLSTAT` / `DBA_HIST_SQL_PLAN` 等历史视图可用，可作为部分历史 SQL 诊断补充。`V$SYSTEM_EVENT` / `V$SYSSTAT` 等当前动态视图仅作为当前状态补充，**不得伪装成两个快照区间的差值**。

```sql
-- 查询快照基本信息（来源：YashanDB 官方文档 - 性能报告 - 快照主要信息）
-- WRM$_SNAPSHOT 表字段：
--   SNAP_ID            快照ID，生成报告需以此为关键参数
--   DBID               保存快照信息的数据库ID（不要与 SRC_DBID 混淆）
--   INSTANCE_NUMBER    实例标识符，同 V$INSTANCE 中的 instance_number
--   STARTUP_TIME       实例启库时间（用于判断两次快照是否在同一连续运行期间）
--   BEGIN_INTERVAL_TIME 快照开始时间
--   END_INTERVAL_TIME   快照结束时间
--   FLUSH_ELAPSED       生成快照时间
--   SNAP_LEVEL          预留字段
--   STATUS              预留字段
--   ERROR_COUNT         预留字段
--   INST_CHANGE_TIME    数据库实例变更时间戳
--   SRC_DBID            性能数据来源数据库ID；DBMS_AWR.AWR_REPORT 的 l_dbid 形参即对应此 SRC_DBID
--   DATABASE_ROLE       数据库角色（PRIMARY / STANDBY / LOGICAL STANDBY）
--   GROUP_ID            组ID
--   GROUP_NODE_ID       组内节点ID

-- 查询最近 N 条快照信息
SELECT SNAP_ID,
       DBID,
       SRC_DBID,
       INSTANCE_NUMBER,
       STARTUP_TIME,
       BEGIN_INTERVAL_TIME,
       END_INTERVAL_TIME,
       FLUSH_ELAPSED,
       DATABASE_ROLE,
       GROUP_ID,
       GROUP_NODE_ID
FROM   SYS.WRM$_SNAPSHOT
ORDER BY SNAP_ID DESC
FETCH FIRST 20 ROWS ONLY;

-- 按指定快照区间查询（当用户提供 begin_snap_id / end_snap_id 时）
SELECT SNAP_ID,
       DBID,
       SRC_DBID,
       INSTANCE_NUMBER,
       STARTUP_TIME,
       BEGIN_INTERVAL_TIME,
       END_INTERVAL_TIME,
       DATABASE_ROLE,
       GROUP_ID,
       GROUP_NODE_ID
FROM   SYS.WRM$_SNAPSHOT
WHERE  SNAP_ID BETWEEN :begin_snap_id AND :end_snap_id
ORDER BY SNAP_ID;
```

> **快照有效性提示**：依据官方文档，数据库连续运行期间的两次快照所生成的报告才是有意义的。`STARTUP_TIME` 有助于在生成报告时对快照ID的有效性进行过滤判断——若两次快照的 `STARTUP_TIME` 不一致，说明期间发生过实例重启，该区间报告可能不完整。

```sql
-- 查询数据库与实例标识（用于确认部署模式下的实例标识）
-- V$DATABASE 字段为 DATABASE_ROLE（非 ROLE），值为 PRIMARY / STANDBY / LOGICAL STANDBY / CASCADE STANDBY
SELECT DATABASE_ID, DATABASE_NAME, DATABASE_ROLE FROM V$DATABASE;

-- V$INSTANCE（单机 / 共享集群 / 分布式集群）
SELECT INSTANCE_NUMBER, INSTANCE_NAME FROM V$INSTANCE;

-- GV$INSTANCE（集群环境，用于获取 INSTANCE_NUMBER / GROUP_ID / GROUP_NODE_ID）
SELECT INSTANCE_NUMBER, GROUP_ID, GROUP_NODE_ID FROM GV$INSTANCE;
```

> **实例标识差异**（依据官方文档 - DBMS_AWR.AWR_REPORT 参数说明）：
> - 单机部署：`l_inst_num = 1`
> - 共享集群 / 分布式集群部署：`l_inst_num` 取自 `GV$INSTANCE.INSTANCE_NUMBER`
> - 存算一体分布式集群部署：`l_inst_num` 取自 `GV$INSTANCE.GROUP_ID` 与 `GROUP_NODE_ID` 的拼接字符串，格式形如 `'3-1'`

```sql
-- 只读补充：当前系统级等待事件统计（来源：参考手册 - 动态性能视图）
-- V$SYSTEM_EVENT 字段：EVENT / WAIT_CLASS / TOTAL_WAITS / TIME_WAITED / AVERAGE_WAIT 等
-- TIME_WAITED 单位：毫秒
SELECT EVENT,
       WAIT_CLASS,
       TOTAL_WAITS,
       TIME_WAITED,
       AVERAGE_WAIT
FROM   V$SYSTEM_EVENT
ORDER BY TIME_WAITED DESC
FETCH FIRST 20 ROWS ONLY;
```

> **注**：`V$SYSTEM_EVENT` 提供的是实例启动以来的累计统计，**非快照区间差值**。AWR 报告中的等待事件为两次快照间的差值，二者语义不同，本 Skill 仅将 `V$SYSTEM_EVENT` 作为**当前状态补充参考**，**不得伪装成两个快照区间的差值**，不替代 AWR 报告分析。

---

## 三、AWR 报告章节解读（用户提供 awr_report_text 时）

### 3.1 Information（数据库 / 主机 / 快照信息）

| 章节 | 关键信息项 | 解读提示 |
|------|-----------|---------|
| Database Information | DB Name / DB Id / Role / Release / Inst ID / Startup Time | 确认报告所属数据库、角色（PRIMARY / STANDBY）、版本；备库报告的负载特征与主库不同 |
| Host Information | Host Name / Platform / CPUs / Cores / Sockets / Memory(GB) | 确认硬件配置，CPU 与内存配置需与 Load Profile 中的负载匹配分析 |
| Snapshot Information | Snap Id / Snap Time / Sessions / Cursor/Sessions / Elapsed / DB Time | 确认报告覆盖时长（Elapsed）与 DB Time；计算 AAS ≈ DB Time / Elapsed，AAS 高于 CPU 数只说明平均活跃并发超过 CPU 数，不单独证明 CPU 已成为瓶颈，需结合 DB CPU 与等待事件判断 |

> **Role 字段说明**：Database Information 中 `Role` 为数据库角色（PRIMARY / STANDBY / CASCADE STANDBY）。备库报告的负载主要来自同步与应用，分析与主库不同。`Unique Name` 与 `Instance` 为兼容字段，无实际含义。

### 3.2 Load Profile（负载概览）

| 信息项 | 含义 | 解读提示 |
|--------|------|---------|
| DB Time(s) | SQL 执行的总时间 | 计算 AAS ≈ DB Time / Elapsed 评估平均活跃并发；AAS 高于 CPU 数只说明平均活跃并发超过 CPU 数，不单独证明 CPU 已成为瓶颈，需结合 DB CPU 与等待事件判断 |
| DB CPU(s) | SQL 执行的 CPU 耗时 | DB CPU 高不直接等同于 CPU 瓶颈，需结合 Top SQL CPU Time、解析开销等综合判断；是否"高"应与历史基线 / 相邻快照比较后再判断 |
| Redo size (bytes) | 产生的 redo 大小 | 反映写负载强度，需与历史基线比较判断是否明显升高 |
| Logical read (blocks) | 逻辑读的块数 | 逻辑读高可能与全表扫描 / 缺索引相关，需结合 SQL 排名与 Segment Statistics 确认；是否"高"应与基线比较 |
| Block changes | 数据块变化数 | 反映写操作强度，需与基线比较 |
| Physical read (blocks) | 物理读的块数 | 物理读高不直接等同于磁盘故障，需结合 Buffer Hit %、I/O 请求次数、热点对象综合判断；是否"高"应与基线比较 |
| Physical write (blocks) | 物理写的块数 | 反映写 I/O 强度，需与基线比较 |
| Read IO requests / Write IO requests | 物理 / 写 IO 请求次数 | 结合 Read IO (MB) 评估 I/O 模式（小块随机 / 大块顺序） |
| Read IO (MB) / Write IO (MB) | 物理 / 写 IO 数据量 | 反映 I/O 吞吐量，需与基线比较 |
| scan rows | 表扫描的行数 | 扫描行数高可能与全表扫描相关，需结合 SQL 排名确认 |
| User calls | 用户级别的调用次数 | 反映用户活跃度 |
| Parses (SQL) | SQL 解析总次数（软解析 + 硬解析） | 解析次数高需结合 Hard parses 判断是否硬解析严重 |
| Hard parses (SQL) | SQL 硬解析次数 | 硬解析高可能与游标复用不足 / 字面量 SQL 相关，需结合 Execute Statistics 确认 |
| Logons | 累计建立数据库连接的次数 | 频繁登录可能提示连接池配置不当 |
| Executes (SQL) | SQL 命令执行次数 | 反映执行活跃度 |
| Rollbacks | 事务回滚次数 | 回滚率高可能提示业务异常，需进一步确认 |
| Transactions | 事务数（回滚数 + 提交数） | 反映事务活跃度 |

> **基线原则**：表中"高 / 偏低"判断均需与历史基线、相邻快照或业务正常时段比较后再判断是否明显升高或偏离，**不凭单一绝对值直接判异常**。

### 3.3 Report Summary（报告摘要）

#### Top 10 Foreground Events by Total Wait Time

| 信息项 | 含义 | 解读提示 |
|--------|------|---------|
| Wait Class | 等待事件所属类别 | 类别见下方速查表 |
| Waits | 等待次数 | |
| Total Wait Time (sec) | 总等待时间 | |
| Avg Wait Time | 平均等待时间 | 单次等待时间长可能提示 I/O 延迟或锁等待 |
| % DB Time | Total Wait Time 占 DB Time 百分比 | 占比高的等待事件需重点关注，但需结合 SQL 排名与对象热点综合判断根因 |

#### Wait Classes by Total Wait Time

| WAIT_CLASS | 含义 | 可能相关根因（参考，需结合场景确认） |
|------------|------|---------------|
| USER I/O | 用户线程 I/O | 可能存在大表全表扫描、回表过多、缺索引等，需结合 SQL 排名与 Segment Statistics 确认 |
| SYSTEM I/O | 后台线程 I/O | 可能与 DBWR 刷盘、checkpoint 等后台活动相关 |
| CONCURRENCY | 内部资源竞争 | 可能存在 latch / spinlock 争用，需结合 Lock Statistics 确认 |
| APPLICATION | 应用层等待 | 可能存在行锁等待，需结合 Segment by Row Lock Waits 确认 |
| COMMIT | 事务提交等待 | 可能与 redo 同步等待相关 |
| CONFIGURATION | 配置类等待 | 可能与 undo / redo / data buffer 配置相关 |
| NETWORK | 网络传输等待 | 可能与结果集较大导致网络传输慢相关 |
| CLUSTER | 集群等待 | 可能与跨节点交互相关，需结合 YAC Statistics 确认 |
| DISTRIBUTED | 分布式等待 | 可能与 CN 等待 DN 应答相关 |
| IDLE | 空闲 | 通常非性能瓶颈，需结合会话状态确认 |

#### SGA Memory Summary

| 信息项 | 含义 |
|--------|------|
| Memory Item Name | 内存项名称 |
| Memory Size (byte) | 内存大小（单位：字节） |

> 解读提示：结合 Load Profile 的 Logical read 与 Buffer Hit % 评估内存配置是否充足。

#### Instance Efficiency Percentages (Target 100%)

> **参考目标说明**：该章节标注的 `Target 100%` 仅为参考目标，**不能单独据此判定缓存不足或配置异常**，必须结合 USER I/O、Physical Read、Top SQL、Segment Statistics 等综合确认；是否偏离应与历史基线 / 相邻快照比较后再判断。

| 信息项 | 含义 | 解读提示 |
|--------|------|---------|
| Redo NoWait % | redo 日志写入过程中未发生等待的比例 | 偏离 100% 可能提示 redo 配置问题，需结合 SYSTEM I/O 等待与基线确认 |
| Buffer Hit % | 缓冲区命中率 | 偏离 100% 可能与物理读高相关，需结合 Physical read、SQL 排名、Segment Statistics 综合判断，不能单独据百分比判定缓存不足 |
| Soft Parse % | 软解析的百分比 | 偏离 100% 可能提示硬解析严重，需结合 Hard parses 与 Execute Statistics 确认 |

#### Execute Statistics

| 信息项 | 含义 |
|--------|------|
| Execute Count | 执行次数 |
| Hard Parse Count | 硬解析次数 |
| Soft Parse Count | 软解析次数 |

### 3.4 SQL Statistics（SQL 排名）

AWR 报告按以下 8 个维度排列 TOP SQL，需综合多维度交叉分析：

| 排名维度 | 解读提示 |
|---------|---------|
| SQL ordered by Elapsed Time | 总耗时最高的 SQL，需结合执行次数判断是单次慢还是高频 |
| SQL ordered by CPU Time | CPU 耗时最高的 SQL，需结合 DB CPU 与解析开销判断是否 CPU 密集 |
| SQL ordered by User I/O Wait Time | User I/O 等待最高的 SQL，需结合 Physical Read 与 Segment Statistics 确认热点对象 |
| SQL ordered by Gets | 逻辑读最高的 SQL，可能存在全表扫描 / 缺索引，需结合执行计划（由慢查询诊断类 Skill 深入） |
| SQL ordered by Reads | 物理读最高的 SQL，需结合 Buffer Hit % 确认是否缓存不足 |
| SQL ordered by Executions | 执行次数最高的 SQL，高频小查询累计开销可能显著 |
| SQL ordered by Parse Calls | 解析次数最高的 SQL，需结合 Hard Parse Count 判断是否硬解析严重 |
| SQL ordered by Sharable Memory | 共享内存占用最高的 SQL，可能存在游标版本过多 |

> **诊断原则**：Top SQL 耗时高不直接等同于 SQL 写法错误，需结合执行计划、逻辑读、返回行数、执行次数等综合判断。SQL 深度诊断（执行计划 / AUTOTRACE）由慢查询诊断类 Skill 负责。

### 3.5 Memory Statistics（内存统计）

| 章节 | 关键信息项 | 解读提示 |
|------|-----------|---------|
| Virtual Memory Total Statistics | Total Blocks / Free Blocks / Opened Blocks / Closed Blocks / Swapped Out Blocks / Ctrl Blocks | 仅统计 HEAP 表；Swapped Out Blocks 高可能提示 VM 不足，需结合参数调优类 Skill |
| System-level Information | Name / Value | 系统级内存统计（Value 单位：字节） |
| VM Buffer Used | SID / Alloc Count / Open Count / Close Count / Free Count / Swap Out Count / Swap In Count / IO Wait Count / Extend Count | 会话级 VM 累计使用，按 Alloc Count 排序 |
| VM Current Open | SID / Open Count / Close Count / Swap Out Count | 会话级当前 VM 使用，按 Open Count 排序 |
| VM Current Swap | SID / Open Count / Close Count / Swap Out Count | 会话级当前 VM 换出，按 Swap Out Count 排序 |

### 3.6 Lock Statistics（锁统计）

| 章节 | 关键信息项 | 解读提示 |
|------|-----------|---------|
| Spinlock Summary | Name / Spincount / Times | Times 高可能提示锁争用，需结合 CONCURRENCY 类等待事件综合判断 |

### 3.7 Segment Statistics（对象热点统计）

> **版本 + 部署模式双重限制**：使用 Segment Statistics 前应同时确认：
> - **版本支持**：依据官方信息，YashanDB **23.4.14** 对 AWR Segment Statistics 能力进行了增强。低于支持版本时不得假设该章节存在或字段完整。
> - **部署模式**：依据官方文档，**Segment Statistics 相关统计指标仅在单机或共享集群部署模式下可用**。分布式集群 / 存算一体分布式集群部署下该章节不生成。
>
> 同时满足上述两项条件时方可解读该章节；任一不满足时，明确提示该章节不生成或可能不完整，不假设其一定可用。

> **记录数限制**：依据官方文档，**Segment Statistics 的统计指标仅返回前 30 条记录**。

| 统计维度 | 含义 | 解读提示（参考，需结合场景确认） |
|---------|------|---------------|
| Segments by Logical Reads | 段的逻辑读次数及占比 | 逻辑读高需确认是否存在全表扫描 / 执行计划错误重复读 |
| Segments by Physical Reads | 段的物理读次数及占比 | 物理读高可能影响业务性能，可能未提前缓存，需结合 DATA_BUFFER_SIZE 评估 |
| Segments by Buffer Busy Waits | 段上 Buffer Busy Waits 次数及占比 | 高时说明数据块存在热点块，可能为热点表反复扫描 / 反向索引 / 递增序列索引 |
| Segments by Xslot Waits | 段上事务槽位不足等待次数及占比 | 高时可能存在高并发事务修改同一表，需考虑调整 INITRANS |
| Segments by Row Lock Waits | 段上行级锁等待次数及占比 | 高时可能发生并发争用与事务阻塞，需检查业务逻辑 |
| Segments by Physical Read Requests | 段的物理读请求次数及占比 | 辅助识别热点块 |
| Segments by DB Blocks Changes | 段的数据块更新次数及占比 | 高时表示对象更新频繁，辅助识别热表 / 热索引 |
| Segments by Global Cache CR Blocks Received | 共享集群下申请一致性读版本次数及占比 | 高时可能发生并发读争抢，需分析业务 SQL 与热点块 |
| Segments by Global Cache Current Blocks Received | 共享集群下申请 Current 所有权次数及占比 | 高时可能发生并发写冲突 |
| Segments by Global Cache Remote Grants | 共享集群下向主节点申请授权次数及占比 | 高时反映集群网络通信开销 |
| Segments by Global Cache Buffer Busy | 共享集群下远程实例缓存争用等待次数及占比 | 高时考虑数据均匀打散 / 调整块大小 / 提高 INITRANS |
| Segments by Table Scans | 段上全扫描次数及占比 | 全扫描时业务性能可能较差，需结合 SQL 排名确认 |
| Segments by Space Alloc Sizes | 两次快照间数据段大小变化及占比 | 定期监控空间增长趋势 |

### 3.8 YAC Statistics（共享集群统计）

> **部署模式限制**：依据官方文档，**YAC Statistics 报告仅在共享集群环境下生成**。非共享集群环境明确提示该章节不生成。

依据 YashanDB 官方 AWR 报告内容，YAC Statistics 包含以下章节：

| 章节 | 关键信息项 | 解读提示 |
|------|-----------|---------|
| YAC Summary | Number of Instances（共享集群实例数）/ Number of GCS Tasks（GCS 后台线程数量） | 共享集群概要信息 |
| Global Cache Load Profile | 按每秒、每个事务统计的集群全局缓存信息：Global Cache blocks received（从其他实例接收的页面数量）/ Global Cache blocks served（发送给其他实例的页面数量）/ GRC messages received（接收的 GRC 消息数量）/ GCS messages received（接收的 GCS 消息数量）/ GLS messages received（接收的 GLS 消息数量） | 集群全局缓存统计，需结合 Wait Classes 中 CLUSTER 类等待综合判断 |
| Global Cache Efficiency Percentages | 集群全局缓存效率百分比（参考目标 Target 100%） | 用于评估集群缓存一致性效率，需结合 Global Cache Load Profile 与 CLUSTER 类等待综合判断，不能单独据某一百分比判定集群瓶颈 |
| Global Cache and Enqueue Services - Workload Characteristics | 集群全局缓存与队列服务的负载特征指标 | 反映集群全局缓存与队列服务的工作负载特征，需结合 YAC Summary 与 Global Cache Load Profile 综合分析 |
| YAC Sys Stats | YAC 系统级统计指标 | 反映共享集群系统级统计，需结合其他 YAC 章节与 Wait Classes 中 CLUSTER / DISTRIBUTED 类等待综合判断 |

> **字段细节来源**：YAC Summary 与 Global Cache Load Profile 的字段含义依据 YashanDB 官方文档（性能报告 - YAC Statistics）确认。Global Cache Efficiency Percentages / Global Cache and Enqueue Services - Workload Characteristics / YAC Sys Stats 的具体字段细节以用户提供的 AWR 报告文本为准，本 Skill 不杜撰未在报告中出现的字段名。

---

## 四、诊断结论与优化建议（参考，不执行）

> **诊断原则**：所有"高 / 偏低"判断均需与历史基线、相邻快照或业务正常时段比较后再判断是否明显升高或偏离；DB CPU 高不直接等同于 CPU 瓶颈，USER I/O 高不直接等同于缺索引，Physical Read 高不直接等同于磁盘故障，Top SQL 耗时高不直接等同于 SQL 写法错误。统一使用"可能 / 需结合 / 需进一步确认"等基于证据的表述。

| 诊断结论 | 关键证据 | 优化方向（交由其他专项 Skill 执行） |
|---------|---------|----------------------------------|
| CPU 负载可能较高 | AAS 高于 CPU 数 + DB CPU 占 DB Time 比例偏离基线 + Top SQL CPU Time 偏高 + Parses / Hard parses 偏高（需结合基线综合判断） | SQL 优化（慢查询诊断类 Skill）/ 参数调优（参数调优类 Skill） |
| I/O 可能存在瓶颈 | USER I/O 等待占比偏高 + Physical Read 较基线明显升高 + Buffer Hit % 偏离 100% + Segment by Physical Reads 偏高（需综合确认） | SQL 优化 / 索引设计 / 缓存调优（参数调优类 Skill） |
| 可能存在全表扫描 | scan rows 偏高 + SQL ordered by Gets 偏高 + Segment by Table Scans 偏高 + Segment by Logical Reads 偏高 | 索引设计（索引设计类 Skill）/ SQL 改写（SQL 改写类 Skill） |
| 内存可能不足 | VM Swapped Out Blocks 偏高 + Buffer Hit % 偏离基线 + VM Current Swap 偏高（需综合确认，不能单凭 Buffer Hit % 判定） | 参数调优（参数调优类 Skill） |
| 锁争用可能存在 | CONCURRENCY 类等待占比偏高 + Spinlock Times 偏高 + Segment by Buffer Busy Waits / Row Lock Waits 偏高 | 锁争用诊断 / 并发优化（专项 Skill） |
| 对象热点可能存在 | Segment Statistics 各维度较基线偏高（需结合 SQL 与等待事件确认） | 索引设计 / 表分区 / 反向索引（专项 Skill） |
| 集群全局缓存开销可能较高 | CLUSTER 类等待占比偏高 + YAC Global Cache Load Profile 偏高 + Segment by Global Cache * 偏高（需综合确认） | 数据分布优化 / 实例亲和（专项 Skill） |
| 解析开销可能较高 | Parses 偏高 + Hard parses 偏高 + Soft Parse % 偏离 100% + SQL ordered by Parse Calls 偏高（需结合基线） | 游标复用 / 绑定变量优化（参数调优类 Skill） |
| 空间增长趋势需关注 | Segment by Space Alloc Sizes 较基线升高 | 空间回收机制（专项 Skill） |

---

## 五、版本兼容说明

> **依据 YashanDB 官方文档**：YashanDB 23.4 各小版本字段与能力可能存在差异，本 Skill 不假设所有小版本完全一致。

- **23.4.14 增强**：依据官方信息，YashanDB 23.4.14 对 AWR / ASH、Segment Statistics、`DBA_HIST_SQLTEXT`、`DBA_HIST_SQLSTAT`、`DBA_HIST_SQL_PLAN` 等能力有增强。若需使用这些增强能力，应先通过 `DESC` 在目标实例确认视图与字段是否存在及可用，不假设所有 23.4 小版本均一致。
- **Segment Statistics 双重限制**：
  - 版本支持：23.4.14 对该能力有增强，低于支持版本时不得假设该章节存在或字段完整；
  - 部署模式：仅在单机或共享集群部署模式下可用，分布式集群 / 存算一体分布式集群部署下不生成该章节。
  - 上述两项须同时满足，任一不满足则不假设该章节可用。
- **YAC Statistics 部署模式限制**：仅在共享集群环境下生成。
- **DBA_HIST 历史视图**：若目标实例版本支持 `DBA_HIST_SQLTEXT` / `DBA_HIST_SQLSTAT` / `DBA_HIST_SQL_PLAN` 等视图，可作为**部分历史 SQL 诊断补充**（用于查询历史 SQL 文本 / 统计 / 执行计划）；使用前应通过 `DESC` 确认字段结构与可用性，**不杜撰不存在的字段**。无法确认则不使用，且回退到以 `awr_report_text` 为主要输入的解读路径。
- **V$SYSTEM_EVENT / V$SYSSTAT 等当前动态视图**：仅作为当前状态补充，**不得伪装成两个快照区间的差值**。
- **其他字段差异**：如某字段、视图或报告章节存在版本差异，应明确适用条件，无法确认则不使用。

---

## 异常处理
- **用户未提供 AWR 报告文本且未提供快照ID**：提示用户提供 AWR 报告内容（通过 `awr_report_text` 参数）或快照区间（`begin_snap_id` / `end_snap_id`），**不自动调用 `DBMS_AWR.AWR_REPORT` 生成报告**，并向用户说明生成 AWR 报告需由具备 DBA 权限的运维人员通过 `DBMS_AWR.AWR_REPORT` 手动调用。
- **仅提供快照ID但未提供报告文本**：从 `WRM$_SNAPSHOT` 只读验证快照元信息（是否存在 / 时间窗口 / DBID / SRC_DBID / INSTANCE_NUMBER / STARTUP_TIME 是否一致等），可结合目标版本确认可用的 `DBA_HIST_*` 历史视图作为部分历史 SQL 诊断补充；明确告知用户"仅凭快照ID无法还原完整 AWR 区间数据"，若需完整区间分析，提示由具备权限的 DBA/运维人员手动调用 `DBMS_AWR.AWR_REPORT` 生成报告后再交由本 Skill 分析。
- **快照区间无效**：若 `begin_snap_id` 与 `end_snap_id` 的 `STARTUP_TIME` 不一致，提示用户该区间可能跨越实例重启，报告可能不完整。
- **快照不存在**：若 `WRM$_SNAPSHOT` 中未查询到指定 `SNAP_ID`，返回明确提示，不自动创建快照。
- **部署模式不支持 Segment Statistics**：分布式集群 / 存算一体分布式集群部署下，或目标版本低于 23.4.14 增强版本时，明确提示该章节不生成或可能不完整，不假设该章节一定可用。
- **部署模式不支持 YAC Statistics**：非共享集群环境，明确提示该章节不生成。
- **DBA_HIST 视图不可用**：若目标实例版本不支持 `DBA_HIST_SQLTEXT` / `DBA_HIST_SQLSTAT` / `DBA_HIST_SQL_PLAN` 等视图，回退到 AWR 报告文本解读与 `WRM$_SNAPSHOT` 快照元信息验证路径，不杜撰不存在的字段，不把 `V$SYSTEM_EVENT` / `V$SYSSTAT` 当前累计值伪装成快照区间差值。
- **AWR 报告文本不完整 / 格式异常**：按可用章节分析，缺失章节明确提示，不影响其余章节解读。
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 本技能仅做只读查询与诊断，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出：输入来源确认（路径 A 报告文本 / 路径 B 仅快照元信息验证 / 仅只读当前视图补充）、部署模式与实例标识确认（仅查询）、AWR 报告各章节解读要点（Load Profile / Top Foreground Events / Wait Classes / SQL 排名 / I/O / Memory / Segment Statistics / YAC Statistics，按 analysis_focus 聚焦或全部分析）、综合瓶颈定位结论（基于多维度证据 + 基线比较，避免绝对化，使用"可能 / 需结合 / 需进一步确认"表述）、优化方向建议（指向其他专项 Skill），全程不执行任何变更操作，不把当前累计 V$ 指标冒充快照区间差值。
