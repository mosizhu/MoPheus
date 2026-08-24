# YashanDB AWR 性能报告诊断 说明文档

## 能力简介
本技能为**严格只读**的诊断分析技能，基于 YashanDB AWR（Automatic Workload Repository）性能报告内容或已存在的快照元信息，分析数据库负载、等待事件、SQL、I/O、内存、对象热点等性能问题，输出诊断结论与优化方向建议。

YashanDB AWR 性能报告基于性能快照（记录于 `WRM$_SNAPSHOT` 表），由 `DBMS_AWR.AWR_REPORT` 存储过程通过两个快照的差值生成，反映一段时间内的数据库性能状态。**`DBMS_AWR.AWR_REPORT` 的 `l_dbid` 形参对应 `WRM$_SNAPSHOT.SRC_DBID`（性能数据来源数据库ID），与 `WRM$_SNAPSHOT.DBID`（保存快照信息的数据库ID）语义不同，本技能不混淆两者。**

本技能的输入分两种路径：
- **路径 A（主要）**：用户提供已自行获取的 AWR 报告内容（`awr_report_text`），由本 Skill 解读分析，进行完整区间分析；
- **路径 B（辅助）**：用户仅提供快照ID（`begin_snap_id` / `end_snap_id`），本 Skill 从 `WRM$_SNAPSHOT` 只读验证快照元信息（是否存在 / 时间窗口 / DBID / SRC_DBID / INSTANCE_NUMBER / STARTUP_TIME 是否一致等）；若目标版本确认可用，可结合 `DBA_HIST_SQLTEXT` / `DBA_HIST_SQLSTAT` / `DBA_HIST_SQL_PLAN` 等历史视图作为部分历史 SQL 诊断补充。**`V$SYSTEM_EVENT` / `V$SYSSTAT` 等当前动态视图仅作为当前状态补充，不得伪装成两个快照区间的差值。**

若用户需要完整 AWR 区间分析而未提供报告，提示由具备权限的 DBA/运维人员手动调用 `DBMS_AWR.AWR_REPORT` 生成报告后再交由本 Skill 分析，本 Skill 本身不自动调用该存储过程。

**关键安全约束**：
- `safe_level = query`，仅做查询与诊断，不执行任何变更；
- **不自动调用 `DBMS_AWR.AWR_REPORT`**（调用存储过程生成报告属于执行 PL/SQL 动作，不作为严格只读 Skill 的自动步骤）；
- **不执行 `DBMS_AWR.CREATE_SNAPSHOT` / `CLEAN_SNAPSHOT` / `DROP_SNAPSHOT_RANGE` / `MODIFY_SNAPSHOT_SETTINGS`**；
- 不把当前累计 `V$` 指标冒充快照区间差值；
- 本技能职责为"AWR 报告分析"，**不做 ASH 报告分析**（ASH 由 `DBMS_WORKLOAD_REPOSITORY.ASH_REPORT_HTML / ASH_REPORT_TEXT` 生成，属于独立 Skill 职责）。

## 适用场景
- 用户提供 AWR 报告文本，需解读分析数据库负载与性能瓶颈（**主要场景**）
- 基于已存在快照ID的事后性能问题分析：先只读验证快照元信息，若需完整区间分析而未提供报告，提示由具备权限的 DBA/运维人员手动调用 `DBMS_AWR.AWR_REPORT` 生成报告后再交由本 Skill 分析
- 数据库负载概览（Load Profile / DB Time / DB CPU / AAS ≈ DB Time / Elapsed）评估
- 等待事件（Top Foreground Events / Wait Classes）热点定位
- TOP SQL（按 Elapsed Time / CPU Time / User I/O / Gets / Reads / Executions / Parse Calls / Sharable Memory 排名）识别
- I/O、内存（VM / SGA）、对象热点（Segment Statistics）分析
- 共享集群环境下的 YAC / Global Cache 性能分析

## 触发话术
- "帮我分析一下这份 YashanDB AWR 报告"
- "分析这两个快照之间的数据库性能"
- "看看 AWR 报告里数据库负载怎么样"
- "AWR 报告显示 USER I/O 等待高，帮我分析原因"
- "帮我看看 AWR 里的 TOP SQL 有什么问题"
- "分析一下 AWR 报告的 Segment Statistics 热点对象"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 |  | YashanDB 实例地址（host:port） |
| awr_report_text | string | 否 |  | 用户已自行获取的 AWR 报告文本内容（HTML 或纯文本，本 Skill 负责解读分析，不自动调用 DBMS_AWR.AWR_REPORT 生成报告）；**作为完整区间分析的主要输入** |
| begin_snap_id | integer | 否 | 0 | 起始快照ID（可选，用于只读验证快照是否存在、时间窗口、数据库/实例标识、STARTUP_TIME 是否一致等元信息；仅凭快照ID无法还原完整 AWR 区间数据，完整分析需以 awr_report_text 为主要输入） |
| end_snap_id | integer | 否 | 0 | 终止快照ID（可选，用于只读验证快照是否存在、时间窗口、数据库/实例标识、STARTUP_TIME 是否一致等元信息；仅凭快照ID无法还原完整 AWR 区间数据，完整分析需以 awr_report_text 为主要输入） |
| dbid | integer | 否 | 0 | 性能数据来源数据库ID（数值语义，可选，对应 WRM$_SNAPSHOT.SRC_DBID；DBMS_AWR.AWR_REPORT 的 l_dbid 形参即对应 SRC_DBID。注意 WRM$_SNAPSHOT.DBID 为保存快照信息的数据库ID，与 SRC_DBID 语义不同，本参数取 SRC_DBID 语义） |
| analysis_focus | string | 否 | all | 分析重点：load_profile / wait_events / top_sql / io / memory / segment / all |

## 输出示例
```
=== 输入来源确认 ===
输入模式：AWR 报告文本解读（用户提供 awr_report_text）
部署模式：单机部署（INSTANCE_NUMBER = 1）

=== AWR 报告 Information ===
Database Information:
  DB Name: sales  DB Id: 121922913  Role: PRIMARY  Release: 23.4.x  Inst ID: 1
  Startup Time: 2026-08-19 10:00:00
Host Information:
  Host Name: node1  Platform: Linux x86_64  CPUs: 16  Cores: 8  Memory(GB): 64
Snapshot Information:
  Snap Id: 143 ~ 144  Snap Time: 2026-08-20 09:00:00 ~ 10:00:00
  Elapsed: 60(min)  DB Time: 1250(min)  Sessions: 25  Cursor/Sessions: 3.2
提示：AAS ≈ DB Time / Elapsed = 1250 / 60 ≈ 20.8，高于 CPU 数(16)，
     只说明平均活跃并发超过 CPU 数量，不单独证明 CPU 已成为瓶颈，
     需进一步结合 DB CPU 与等待事件判断

=== Load Profile（按每秒/每事务） ===
DB Time(s): 20.8  DB CPU(s): 8.5  Redo size: 1.2M
Logical read: 125000  Block changes: 3200  Physical read: 8500  Physical write: 1200
Read IO requests: 8500  Write IO requests: 1200  Read IO(MB): 66  Write IO(MB): 9
scan rows: 450000  User calls: 3200  Parses: 1800  Hard parses: 150
Executes: 2100  Rollbacks: 5  Transactions: 180
提示：Physical read 是否明显升高需与历史基线 / 相邻快照比较后再判断，
     需结合 Buffer Hit %、SQL 排名、Segment Statistics 综合确认

=== Report Summary ===
Top 10 Foreground Events by Total Wait Time:
  1. Wait Class: USER I/O  Waits: 125000  Total Wait: 450s  %DB Time: 36%
  2. Wait Class: CONCURRENCY  Waits: 8500  Total Wait: 180s  %DB Time: 14%
提示：USER I/O 等待占比(36%)相对其他 Wait Class 偏高，需结合基线 / 相邻快照比较是否明显升高，并需结合 SQL ordered by User I/O Wait Time 与 Segment by Physical Reads 综合确认

Instance Efficiency Percentages (Target 100% 仅为参考目标，不能单独据百分比判定缓存不足):
  Buffer Hit %: 93.2%  Soft Parse %: 91.6%  Redo NoWait %: 99.8%
提示：Buffer Hit % 偏离 100% 参考目标，可能与 Physical Read 相关，
     需结合 SQL 排名、对象热点与基线综合确认，不能单独据百分比判定缓存不足

=== SQL Statistics ===
SQL ordered by Elapsed Time:
  1. SQL_ID: 8xk1p2q3r4s5t  Elapsed: 280s  CPU: 95s  Executions: 12580  Buffer Gets: 2450000
  2. SQL_ID: 3jd5aq4g9t7gf  Elapsed: 150s  CPU: 40s  Executions: 850    Buffer Gets: 980000
SQL ordered by Gets:
  1. SQL_ID: 8xk1p2q3r4s5t  Buffer Gets: 2450000  Physical Reads: 850000
提示：SQL 8xk1p2q3r4s5t 在 Elapsed Time 与 Gets 两维度均排第一，
     需结合执行计划与对象热点确认是否全表扫描（交由慢查询诊断类 Skill 深入）

=== Segment Statistics（需同时确认版本支持 + 部署模式为单机或共享集群；仅前30条） ===
Segments by Logical Reads:
  1. OWNER.ORDERS  Logical Reads: 1850000  %Total: 42%
  2. OWNER.ORDER_ITEMS  Logical Reads: 620000  %Total: 14%
Segments by Physical Reads:
  1. OWNER.ORDERS  Physical Reads: 680000  %Total: 55%
提示：ORDERS 表在 Logical Reads 与 Physical Reads 均排第一，
     可能存在全表扫描或缺索引，需结合 SQL 排名与执行计划进一步确认（交由慢查询诊断类 Skill）

=== 综合瓶颈定位结论（基于多维度证据 + 基线比较，避免绝对化） ===
1. I/O 可能存在瓶颈：
   证据：USER I/O 等待占比 36% + Physical Read 较基线明显升高 + Buffer Hit % 偏离 100% + Segment by Physical Reads 偏高（需综合确认）
   优化方向：SQL 优化 / 索引设计 / 缓存调优（参数调优类 Skill）
2. 可能存在全表扫描：
   证据：scan rows 偏高 + SQL ordered by Gets 偏高 + Segment by Table Scans + ORDERS 表热点
   优化方向：索引设计（索引设计类 Skill）/ SQL 改写（SQL 改写类 Skill）

=== 优化方向建议（参考，不执行） ===
- SQL 深度诊断（执行计划 / AUTOTRACE）→ 慢查询诊断类 Skill
- 索引设计 → 索引设计类 Skill
- 参数调优（DATA_BUFFER_SIZE / VM）→ 参数调优类 Skill
- 快照策略调整（保留时间 / 采集间隔）→ 提示用户由具备权限的运维人员通过 DBMS_AWR.MODIFY_SNAPSHOT_SETTINGS 处理
```

## 安全边界
- 安全等级为 `query`（只读安全），仅做查询与诊断。
- **不自动调用 `DBMS_AWR.AWR_REPORT`**（调用存储过程生成报告，不作为只读 Skill 的自动步骤）。
- **不执行 `DBMS_AWR.CREATE_SNAPSHOT`**（会产生新的快照记录）。
- **不执行 `DBMS_AWR.CLEAN_SNAPSHOT`**（会删除历史快照数据）。
- **不执行 `DBMS_AWR.DROP_SNAPSHOT_RANGE`**（会删除历史快照数据）。
- **不执行 `DBMS_AWR.MODIFY_SNAPSHOT_SETTINGS`**（会修改快照保留策略与采集间隔）。
- 不修改数据库参数、不修改快照保留策略、不修改快照采集间隔。
- 不删除历史快照、不执行 DDL / DML。
- 不执行自动调优、不自动修复。
- **不做 ASH 报告专项分析**（ASH 报告由 `DBMS_WORKLOAD_REPOSITORY.ASH_REPORT_HTML / ASH_REPORT_TEXT` 生成，属于独立 Skill 职责）。
- 不调用其他 Skill、不终止会话、单次执行耗时 ≤3s，无第三方依赖、无外部资源引用。

## 禁用场景
- 不自动调用 `DBMS_AWR.AWR_REPORT` 生成报告
- 不执行 `DBMS_AWR.CREATE_SNAPSHOT` / `CLEAN_SNAPSHOT` / `DROP_SNAPSHOT_RANGE` / `MODIFY_SNAPSHOT_SETTINGS`
- 不修改数据库参数（含快照保留策略与采集间隔，交由快照策略类 Skill / 运维人员处理）
- 不删除历史快照、不执行 DDL / DML
- 不执行自动调优、不自动修复
- 不做 ASH 报告专项分析（交由 ASH 分析类 Skill）
- 不创建 / 删除索引（交由索引设计类 Skill）
- 不刷新统计信息（交由统计刷新类 Skill）
- 不执行 SQL 改写（交由 SQL 改写类 Skill）
- 不调用其他 Skill

## 部署模式限制
依据 YashanDB 官方文档（性能调优 - 性能调优特性与工具 - 性能报告）：

### 实例标识差异（来源：DBMS_AWR.AWR_REPORT 参数说明）
- **单机部署**：实例标识为 `1`
- **共享集群 / 分布式集群部署**：实例标识取自 `GV$INSTANCE.INSTANCE_NUMBER`
- **存算一体分布式集群部署**：实例标识取自 `GV$INSTANCE.GROUP_ID` 与 `GROUP_NODE_ID` 的拼接字符串，格式形如 `'3-1'`

### AWR 报告章节可用性差异
- **Segment Statistics**（**版本 + 部署模式双重限制**）：
  - 版本支持：依据官方信息，YashanDB 23.4.14 对 AWR Segment Statistics 能力进行了增强。低于支持版本时不得假设该章节存在或字段完整。
  - 部署模式：相关统计指标**仅在单机或共享集群部署模式下可用**。分布式集群 / 存算一体分布式集群部署下该章节不生成。
  - 上述两项须同时满足，任一不满足则不假设该章节可用。
  - 记录数限制：依据官方文档，统计指标仅返回前 30 条记录。
- **YAC Statistics**：报告**仅在共享集群环境下生成**。非共享集群环境明确提示该章节不生成。依据 YashanDB 官方 AWR 报告内容，YAC Statistics 包含 5 个章节：YAC Summary / Global Cache Load Profile / Global Cache Efficiency Percentages / Global Cache and Enqueue Services - Workload Characteristics / YAC Sys Stats。其中 YAC Summary 与 Global Cache Load Profile 的字段含义依据官方文档确认，其余 3 个章节的具体字段细节以用户提供的 AWR 报告文本为准，本 Skill 不杜撰未在报告中出现的字段名。

## YashanDB 技术依据
本技能所用视图 / 包 / 报告章节均来源于 YashanDB 官方文档（23.4 版本）：

> **版本兼容说明**：YashanDB 23.4 各小版本字段与能力可能存在差异，本 Skill 不假设所有小版本完全一致。依据官方信息，23.4.14 对 AWR / ASH、Segment Statistics、`DBA_HIST_SQLTEXT`、`DBA_HIST_SQLSTAT`、`DBA_HIST_SQL_PLAN` 等能力有增强。若需使用增强能力，应先通过 `DESC` 在目标实例确认视图与字段是否存在及可用，无法确认则不使用。

### AWR 性能报告体系（来源：性能调优 - 性能调优特性与工具 - 性能报告）
- **AWR 报告**：YashanDB 每隔一段时间将数据库状态数据保存快照到 `WRM$_SNAPSHOT` 表，状态数据包括等待事件、指标数据、空间使用统计、SQL 状态信息等。性能报告通过对比两份历史快照反映数据库在一个时间段内的状态，为数据库异常提供事后分析和诊断依据。
- **ASH 报告**：轻量级性能诊断工具，通过周期性采样活跃会话状态收集性能数据。**本技能不做 ASH 分析**。

### 快照主要信息（来源：性能报告 - 快照主要信息，即 WRM$_SNAPSHOT 表内容）
官方文档明确定义的列：

| 列名 | 说明 |
|------|------|
| SNAP_ID | 快照ID，每次快照的标识，生成报告需以此为关键参数 |
| DBID | **保存快照信息的数据库ID**（不要与 SRC_DBID 混淆） |
| INSTANCE_NUMBER | 实例标识符，同 V$INSTANCE 中的 instance_number |
| STARTUP_TIME | 实例启库时间（数据库连续运行期间的两次快照所生成的报告才是有意义的） |
| BEGIN_INTERVAL_TIME | 快照开始时间 |
| END_INTERVAL_TIME | 快照结束时间 |
| FLUSH_ELAPSED | 生成快照时间 |
| SNAP_LEVEL | 预留字段 |
| STATUS | 预留字段 |
| ERROR_COUNT | 预留字段 |
| INST_CHANGE_TIME | 数据库实例变更时间戳 |
| SRC_DBID | **性能数据来源数据库ID；DBMS_AWR.AWR_REPORT 的 l_dbid 形参即对应此 SRC_DBID** |
| DATABASE_ROLE | 数据库角色（PRIMARY / STANDBY / LOGICAL STANDBY） |
| GROUP_ID | 组ID |
| GROUP_NODE_ID | 组内节点ID |

> **DBID 与 SRC_DBID 语义区别**：
> - `WRM$_SNAPSHOT.DBID`：保存快照信息的数据库ID。
> - `WRM$_SNAPSHOT.SRC_DBID`：性能数据来源数据库ID；`DBMS_AWR.AWR_REPORT` 的 `l_dbid` 形参即对应此 SRC_DBID。
> - 本技能 `dbid` 参数取 SRC_DBID 语义，不混淆两者。

### DBMS_AWR 包（来源：SQL 开发 - 内置高级包 - DBMS_AWR）
`DBMS_AWR` 包提供性能报告相关功能。本技能**仅读取快照信息，不执行以下存储过程**：

| 子程序 | 功能 | 本技能是否执行 |
|--------|------|--------------|
| `CREATE_SNAPSHOT()` | 创建快照，在 WRM$_SNAPSHOT 表新增记录 | **不执行**（会产生新快照） |
| `AWR_REPORT(l_dbid, l_inst_num, l_bid, l_eid, l_options, l_format)` | 生成性能报告，直接输出报告文本 | **不自动执行**（调用存储过程，不作为只读 Skill 自动步骤） |
| `CLEAN_SNAPSHOT()` | 清理超过保存时间的快照 | **不执行**（会删除历史快照） |
| `DROP_SNAPSHOT_RANGE(low_snap_id, high_snap_id, dbid)` | 删除指定区间快照 | **不执行**（会删除历史快照） |
| `MODIFY_SNAPSHOT_SETTINGS(retention, interval, dbid, topnsql)` | 修改快照保留时间与采集间隔 | **不执行**（会修改快照策略） |

> **DBMS_AWR 与 DBMS_WORKLOAD_REPOSITORY 的区别**：
> - **DBMS_AWR**：用于 YashanDB AWR 性能快照与性能报告（CREATE_SNAPSHOT / AWR_REPORT / CLEAN_SNAPSHOT / DROP_SNAPSHOT_RANGE / MODIFY_SNAPSHOT_SETTINGS）。
> - **DBMS_WORKLOAD_REPOSITORY**：主要用于 ASH 功能交互（ASH_REPORT_HTML / ASH_REPORT_TEXT）、ASH 持久化等能力。
> - 本技能职责为"AWR 报告分析"，不混淆两者，不做 ASH 报告分析。

### AWR 报告章节（来源：性能报告 - 报告内容）
官方文档定义的 AWR 报告章节：

| 章节 | 包含内容 | 部署模式 / 版本限制 |
|------|---------|--------------|
| Information | Database Information / Host Information / Snapshot Information | 全模式 |
| Load Profile | DB Time / DB CPU / Redo / Logical read / Block changes / Physical read/write / Read-Write IO requests / Read-Write IO / scan rows / User calls / Parses / Hard parses / Logons / Executes / Rollbacks / Transactions | 全模式 |
| Report Summary | Top 10 Foreground Events by Total Wait Time / Wait Classes by Total Wait Time / SGA Memory Summary / Instance Efficiency Percentages (Target 100%) / Execute Statistics | 全模式 |
| SQL Statistics | SQL ordered by Elapsed Time / CPU Time / User I/O Wait Time / Gets / Reads / Executions / Parse Calls / Sharable Memory | 全模式 |
| Memory Statistics | Virtual Memory Total Statistics（仅 HEAP 表）/ System-level Information / VM Buffer Used / VM Current Open / VM Current Swap | 全模式 |
| Lock Statistics | Spinlock Summary | 全模式 |
| Segment Statistics | Segments by Logical Reads / Physical Reads / Buffer Busy Waits / Xslot Waits / Row Lock Waits / Physical Read Requests / DB Blocks Changes / Global Cache CR Blocks Received / Global Cache Current Blocks Received / Global Cache Remote Grants / Global Cache Buffer Busy / Table Scans / Space Alloc Sizes（仅前30条） | **版本 23.4.14 增强 + 部署模式为单机或共享集群（两项须同时满足）** |
| YAC Statistics | YAC Summary / Global Cache Load Profile / Global Cache Efficiency Percentages / Global Cache and Enqueue Services - Workload Characteristics / YAC Sys Stats | **仅共享集群环境生成** |

### 只读系统视图（来源：参考手册 - 系统视图 - 动态性能视图）
- `V$DATABASE`：数据库信息（DATABASE_ID / DATABASE_NAME / **DATABASE_ROLE**）—— 字段为 `DATABASE_ROLE`（非 `ROLE`），值为 PRIMARY / STANDBY / LOGICAL STANDBY / CASCADE STANDBY
- `V$INSTANCE`：实例信息（INSTANCE_NUMBER / INSTANCE_NAME）
- `GV$INSTANCE`：集群环境实例信息（INSTANCE_NUMBER / GROUP_ID / GROUP_NODE_ID）
- `V$SYSTEM_EVENT`：系统级等待事件统计（EVENT / WAIT_CLASS / TOTAL_WAITS / TIME_WAITED / AVERAGE_WAIT，TIME_WAITED 单位毫秒）——提供实例启动以来**累计统计，非快照区间差值**，仅作当前状态补充参考，**不得伪装成两个快照区间的差值**
- `V$SYSSTAT`：系统级统计信息——同上，累计统计，仅作当前状态补充参考
- 分布式集群可使用对应 `DV$` 前缀视图查看所有节点

### WAIT_CLASS 类别（来源：参考手册 - 等待事件）
- `APPLICATION` / `CONCURRENCY` / `COMMIT` / `USER I/O` / `SYSTEM I/O` / `OTHER` / `IDLE` / `NETWORK` / `CONFIGURATION` / `CLUSTER` / `DISTRIBUTED`

## 异常处理
- **用户未提供 AWR 报告文本且未提供快照ID**：提示用户提供 AWR 报告内容（`awr_report_text`）或快照区间（`begin_snap_id` / `end_snap_id`），**不自动调用 `DBMS_AWR.AWR_REPORT` 生成报告**，并向用户说明生成 AWR 报告需由具备 DBA 权限的运维人员通过 `DBMS_AWR.AWR_REPORT` 手动调用。
- **仅提供快照ID但未提供报告文本**：从 `WRM$_SNAPSHOT` 只读验证快照元信息（是否存在 / 时间窗口 / DBID / SRC_DBID / INSTANCE_NUMBER / STARTUP_TIME 是否一致等），可结合目标版本确认可用的 `DBA_HIST_*` 历史视图作为部分历史 SQL 诊断补充；明确告知用户"仅凭快照ID无法还原完整 AWR 区间数据"，若需完整区间分析，提示由具备权限的 DBA/运维人员手动调用 `DBMS_AWR.AWR_REPORT` 生成报告后再交由本 Skill 分析。
- **快照区间无效**：若 `begin_snap_id` 与 `end_snap_id` 的 `STARTUP_TIME` 不一致，提示用户该区间可能跨越实例重启，报告可能不完整。
- **快照不存在**：若 `WRM$_SNAPSHOT` 中未查询到指定 `SNAP_ID`，返回明确提示，不自动创建快照。
- **部署模式不支持 Segment Statistics**：分布式集群 / 存算一体分布式集群部署下，或目标版本低于 23.4.14 增强版本时，明确提示该章节不生成或可能不完整，不假设其一定可用。
- **部署模式不支持 YAC Statistics**：非共享集群环境，明确提示该章节不生成。
- **DBA_HIST 视图不可用**：若目标实例版本不支持 `DBA_HIST_SQLTEXT` / `DBA_HIST_SQLSTAT` / `DBA_HIST_SQL_PLAN` 等视图，回退到 AWR 报告文本解读与 `WRM$_SNAPSHOT` 快照元信息验证路径，不杜撰不存在的字段，不把 `V$SYSTEM_EVENT` / `V$SYSSTAT` 当前累计值伪装成快照区间差值。
- **AWR 报告文本不完整 / 格式异常**：按可用章节分析，缺失章节明确提示，不影响其余章节解读。
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。

## 版本记录
- v1.0.0（2026-08-20）：新建。基于 YashanDB AWR 性能报告的只读诊断分析，单一职责，不执行任何变更。依据官方文档确认 AWR 报告体系（WRM$_SNAPSHOT / DBMS_AWR.AWR_REPORT）、报告章节（Information / Load Profile / Report Summary / SQL Statistics / Memory Statistics / Lock Statistics / Segment Statistics / YAC Statistics）、实例标识部署模式差异、Segment Statistics 与 YAC Statistics 部署模式限制。严格区分 DBMS_AWR（AWR）与 DBMS_WORKLOAD_REPOSITORY（ASH），不做 ASH 报告分析。
- v1.1.0（2026-08-20）：准确性修订。
  - 修正 `V$DATABASE` 字段错误：`ROLE` → `DATABASE_ROLE`（值为 PRIMARY / STANDBY / LOGICAL STANDBY / CASCADE STANDBY）。
  - `dbid` 参数类型由 string 改为 integer，默认值 0；明确 `WRM$_SNAPSHOT.DBID`（保存快照信息的数据库ID）与 `SRC_DBID`（性能数据来源数据库ID）语义差异，`DBMS_AWR.AWR_REPORT` 的 `l_dbid` 形参对应 SRC_DBID。
  - 收紧"仅凭快照ID进行AWR诊断"的能力描述：`awr_report_text` 为完整区间分析的主要输入；`begin_snap_id` / `end_snap_id` 仅用于只读验证快照元信息；目标版本确认可用时可结合 `DBA_HIST_*` 历史视图作为部分历史 SQL 诊断补充；`V$SYSTEM_EVENT` / `V$SYSSTAT` 仅作当前状态补充，不得伪装成两个快照区间的差值；用户需要完整区间分析而未提供报告时，提示由 DBA/运维人员手动调用 `DBMS_AWR.AWR_REPORT` 生成报告后再交由本 Skill 分析，本 Skill 不自动调用该存储过程。
  - 补充 Segment Statistics 版本条件：YashanDB 23.4.14 对 AWR Segment Statistics 能力进行了增强，使用前须同时确认版本支持 + 部署模式为单机或共享集群。
  - 补全 YAC Statistics 官方章节为 5 节：YAC Summary / Global Cache Load Profile / Global Cache Efficiency Percentages / Global Cache and Enqueue Services - Workload Characteristics / YAC Sys Stats。
  - 避免无基线的绝对性能判断：DB Time / Elapsed 改为 AAS ≈ DB Time / Elapsed 评估平均活跃负载；AAS 高于 CPU 数只说明平均活跃并发超过 CPU 数量，不单独证明 CPU 瓶颈；Buffer Hit % 偏离 100% 参考目标，不能单独据百分比判定缓存不足；所有"高/偏低"判断均需与历史基线 / 相邻快照 / 业务正常时段比较后再判断。
