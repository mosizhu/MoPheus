---
name: "db-yashandb-diagnose-deadlock"
description: "YashanDB 死锁诊断分析技能。核心能力：解析用户已提供的死锁 trace / Deadlock graph（由 SMON 后台线程自动检测并 dump 到对应会话 trace 文件，无法手工触发），识别死锁参与会话、资源持有者 Blocker / 资源请求者 Waiter、锁资源（TM-XXXX-XXXX 表锁资源对应 object id / TX-XXXX-XXXX 事务锁与 xslot 锁资源对应 xext+xnode+xsn）、持有锁 holds / 请求锁 waits、current SQL 与绑定参数（23.4.8+ 版本支持，23.4.14+ 可由隐藏参数 _ENABLE_DEADLOCK_PARAM 控制开关，默认开启），重建死锁等待环；并结合 V$LOCK / V$LOCKED_OBJECT / V$TRANSACTION / V$SESSION / V$SQL 等只读视图进行当前状态辅助诊断。明确区分历史死锁现场（trace）与当前动态状态（V$ 视图），不拿当前锁状态冒充历史死锁现场。适用场景：发生死锁后的根因分析、Deadlock graph 解读、死锁等待环重建、加锁顺序与并发冲突诊断。禁用场景：本技能严格只读，不执行 ALTER SYSTEM DUMP（死锁 dump 本身无法手工触发且会产生磁盘写）、不修改 _ENABLE_DEADLOCK_PARAM 等隐藏参数、不 KILL SESSION、不 COMMIT / ROLLBACK、不修改事务与锁超时参数、不执行 DDL / DML、不自动解锁、不自动重试业务事务。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "YashanDB 实例地址（host:port），用于上下文与当前状态只读辅助查询"
  - name: "deadlock_trace_text"
    type: "string"
    required: false
    default: ""
    desc: "用户已自行获取的死锁 trace 文本内容（含 Deadlock graph 与 waiting sessions 信息，可选，本 Skill 负责解析分析，不自动执行 ALTER SYSTEM DUMP 获取）；作为历史死锁深度分析的主要输入"
  - name: "sid"
    type: "integer"
    required: false
    default: 0
    desc: "会话ID（可选，用于当前锁 / 事务 / 会话状态辅助查询；仅反映当前状态，不能冒充历史死锁现场）"
  - name: "sql_id"
    type: "string"
    required: false
    default: ""
    desc: "SQL_ID（可选，用于从 V$SQL / V$SQLAREA 查询死锁相关 SQL 的文本与统计作为辅助补充）"
support_db: yashandb
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-20"
---

# YashanDB 死锁诊断

本技能为严格只读的诊断分析技能，解析用户已提供的死锁 trace / Deadlock graph，识别死锁参与会话、Blocker / Waiter、锁资源、SQL 与绑定参数，重建死锁等待环，并结合只读锁 / 事务 / 会话视图进行当前状态辅助诊断，输出死锁根因分析与规避建议。本技能不执行任何会改变数据库、会话或事务状态的操作。

> **关键安全说明**：
> - YashanDB 死锁由后台线程 SMON 定时自动检测，检测到死锁后数据库会选择死锁环中的某一个会话返回错误，并**自动**将死锁环信息 dump 到该会话对应的 trace 文件中；**死锁信息无法手工通过 SQL 语句转储**，只能在检测到死锁时自动触发。
> - 本技能 `safe_level = query`，**不执行 `ALTER SYSTEM DUMP`**（dump 涉及磁盘写，且死锁 dump 本身无法手工触发）；**不 KILL SESSION**、**不 COMMIT / ROLLBACK**、**不修改事务 / 锁超时参数 / 数据库参数 / 隐藏参数**（不修改 `_ENABLE_DEADLOCK_PARAM`）、**不执行 DDL / DML**、**不自动解锁**、**不自动重试业务事务**。
> - **历史死锁与当前状态边界**：用户提供的 `deadlock_trace_text` 是历史死锁深度分析的主要输入；`V$LOCK` / `V$SESSION` / `V$TRANSACTION` 等动态视图**只反映当前状态**，若死锁已被数据库检测并打破，当时的等待关系可能已经消失，**不得拿当前锁状态冒充历史死锁发生时的状态**。

---

## 核心能力
- **解析用户已提供的死锁 trace / Deadlock graph**：识别 `Resource Name`（`TM-XXXX-XXXX` 表锁资源 / `TX-XXXX-XXXX` 事务锁与 xslot 锁资源）、`Blocker(s)` / `Waiter(s)`、`instId` / `session` / `serial`、`holds` / `waits`（X 排它锁 / S 共享锁）、`current SQL` 与 `bind params`（版本支持且未关闭时）
- **重建死锁等待环**：依据 Deadlock graph 中的持有 / 等待关系，还原"会话 A 持有什么 → 正在等待什么 → 被哪个会话持有 → 会话 B 又等待什么 → 是否最终形成闭环"
- **解析 waiting sessions 上下文**：提取每个参与会话的 `sid` / `serial` / `user` / `current SQL` / `bind params`，并结合 SQL 条件与锁资源判断
- **当前状态只读辅助诊断**：查询 `V$LOCK` / `V$LOCKED_OBJECT` / `V$TRANSACTION` / `V$SESSION` / `V$SQL` / `V$SQLAREA` 等只读视图补充当前锁 / 事务 / 会话 / SQL 状态——仅作当前状态补充，**不冒充历史死锁现场**
- **TM / TX 资源标识解读**（依据 YashanDB 官方定义，不套用 Oracle / MySQL 解释）：
  - `TM-XXXX-XXXX`：表锁资源，`XXXX-XXXX` 为 object id，即表对象 ID
  - `TX-XXXX-XXXX`：事务锁与 xslot 锁资源，`XXXX-XXXX` 为 `xext`（前两位16进制数）+ `xnode`（中间两位16进制数）+ `xsn`（后四位16进制数）
- **处理版本兼容差异**：依据 YashanDB Release Notes，**23.4.8** 增强了死锁日志绑定参数输出能力，按 2000 字节上限输出绑定参数实际值及 SID / SERIAL# 等会话上下文；**23.4.14** 进一步支持通过隐藏参数 `_ENABLE_DEADLOCK_PARAM`（默认开启）控制该能力；早期版本或该参数被关闭时，trace 未出现 `bind params` 不得直接推断"SQL 没有绑定变量"，只能说明"当前 trace 未提供绑定参数实际值"。本 Skill 仅说明该配置事实，**不修改 `_ENABLE_DEADLOCK_PARAM`**，不执行任何隐藏参数变更
- **输出根因分析与规避建议**：明确区分事实证据 / 推断 / 待确认项，给出避免死锁的优化方向（不执行修改）

## 适用场景
- 发生死锁后的根因分析（用户提供死锁 trace / Deadlock graph）
- Deadlock graph 解读：识别 Blocker / Waiter / 资源 / 持有锁 / 请求锁 / SQL / 绑定参数
- 死锁等待环重建与闭环验证
- 加锁顺序不一致 / 并发冲突导致的死锁诊断
- 当前仍存在的锁等待 / 事务状态辅助确认（仅作当前状态补充）

## 禁用场景 / 安全边界
- **严格只读**：仅做 trace 解析与只读查询诊断，输出建议不执行变更
- **不执行 `ALTER SYSTEM DUMP`**（dump 涉及磁盘写；且依据官方文档，死锁信息无法手工通过 SQL 语句转储，只能在检测到死锁时自动触发）
- **不手动制造死锁**
- **不执行 `LOCK TABLE`**
- **不执行 `DBMS_LOCK.REQUEST / CONVERT / RELEASE` 等主动锁操作**
- **不 KILL SESSION**（不执行 `ALTER SYSTEM KILL SESSION` / `DISCONNECT SESSION`）
- **不强制终止 blocker / waiter**
- **不执行 `COMMIT` / `ROLLBACK`**，不修改事务
- **不修改锁超时参数 / 数据库参数**
- **不修改隐藏参数**（不修改 `_ENABLE_DEADLOCK_PARAM`，不执行任何 `ALTER SYSTEM SET` 隐藏参数变更；本 Skill 仅说明该参数的配置事实）
- **不执行 DDL / DML**
- **不自动修复死锁**、**不自动重试业务事务**
- 不调用其它 Skill、仅按需手动触发，单次执行耗时 ≤3s

---

## 一、推理框架：死锁诊断链

```
用户提供死锁 trace / 报告死锁
    |
    v
[1] 确认输入来源（分级处理）
    | 路径 A（主要）：用户提供 deadlock_trace_text（死锁 trace 文本）
    |   → 解析 Deadlock graph 与 waiting sessions，重建历史死锁等待环
    |   → 历史死锁分析优先依赖 trace 内容
    | 路径 B（辅助）：用户未提供 trace，仅提供 sid / sql_id 或无任何死锁现场
    |   → 只能查询当前 V$LOCK / V$SESSION / V$TRANSACTION 等动态视图分析当前锁状态
    |   → 必须明确能力限制：不得声称已还原历史死锁
    |   → 提示用户：死锁 trace 由 SMON 自动 dump 到对应会话 trace 文件
    |     （默认文件名 {dbname}yas{sid}.trc），需由具备权限的运维人员获取后提供
    | 两者皆无 → 提示用户提供死锁 trace，不自动执行 ALTER SYSTEM DUMP
    v
[2] 解析 Deadlock graph（trace 提供时）
    | 提取 Resource Name（TM-XXXX-XXXX / TX-XXXX-XXXX）
    | 提取每个资源的 Blocker(s)：instId / session / holds / serial
    | 提取每个资源的 Waiter(s)：instId / session / waits / serial
    | 解读 holds / waits 锁类型：X（排它锁）/ S（共享锁）
    v
[3] 解析 waiting sessions 上下文（trace 提供时）
    | 提取每个参与会话：sid / serial / user / current SQL / bind params
    | 注意版本差异：23.4.8+ 才具备 bind params 实际值输出能力（2000 字节上限）
    |   23.4.14+ 该能力可通过 _ENABLE_DEADLOCK_PARAM（默认开启）控制
    |   trace 未出现 bind params 时，不得直接推断"SQL 没有绑定变量"
    |   只能说明"当前 trace 未提供绑定参数实际值"
    v
[4] 重建死锁等待环（基于 trace 证据）
    | 会话 A 持有资源 R1 → 等待资源 R2
    | 会话 B 持有资源 R2 → 等待资源 R1
    | 验证是否形成闭环（A→R2→B→R1→A）
    | 多资源 / 多会话场景逐边还原依赖关系
    v
[5] 当前状态只读辅助查询（仅作补充，不冒充历史现场）
    | V$LOCK：当前锁持有 / 等待（LMODE / REQUEST 为字符串：TS/TX/ROW/KEY 等）
    | V$LOCKED_OBJECT：当前对象锁（XEXT/XNODE/XSN/OBJECT_ID/SESSION_ID/LMODE）
    | V$TRANSACTION：当前事务（XID/SID/XEXT/XNODE/XSN/STATUS/START_DATE）
    | V$SESSION：当前会话（SID/SERIAL#/XID/LOCKWAIT/WAIT_EVENT/SQL_ID 等）
    | V$SQL / V$SQLAREA：SQL 文本与统计
    | 注意：若死锁已被打破，当时等待关系可能已消失，不得用当前状态冒充历史现场
    v
[6] 根因分析与规避建议（区分事实 / 推断 / 待确认）
    | 事实：trace 中明确记录的资源、会话、SQL、绑定参数
    | 推断：基于资源类型与 SQL 条件的加锁顺序推断（需标注为推断）
    | 待确认：trace 未提供或当前视图无法印证的信息
    | 输出优化方向（不执行修改）：统一访问顺序 / 收敛事务 / 索引设计等
```

---

## 二、YashanDB 死锁机制与 trace 文件（依据官方文档）

> **来源**：YashanDB 官方文档（23.4）- 数据库管理 - 故障诊断 - dump（死锁检测诊断数据）。

### 2.1 死锁自动检测与 dump 机制

- YashanDB 提供死锁自动检测机制，**后台线程 SMON 会定时检测是否发生死锁**。
- 若检测到死锁，会**自动**将死锁环信息 dump 到对应的 trace 文件中。
- 当数据库后台线程检测到出现死锁时，会选择死锁环中的**某一个会话返回相应报错**，同时自动 dump 对应的死锁信息到**该会话对应的 trace 文件**中。
- **死锁信息无法手动通过 SQL 语句转储**，只能在检测到死锁时自动触发。

### 2.2 死锁环信息内容

死锁环信息包括：资源标识、资源持有者、资源请求者、死锁会话ID、会话用户、会话执行的 SQL 语句以及 SQL 语句的绑定参数具体值等。

### 2.3 资源标识（依据 YashanDB 官方定义，不套用 Oracle / MySQL 解释）

| 资源标识 | 含义 | 标识编码 |
|---------|------|---------|
| `TM-XXXX-XXXX` | 表锁资源 | `XXXX-XXXX` 为 object id，即表对象 ID |
| `TX-XXXX-XXXX` | 事务锁与 xslot 锁资源 | `XXXX-XXXX` 为 `xext`（前两位16进制数）+ `xnode`（中间两位16进制数）+ `xsn`（后四位16进制数） |

### 2.4 锁类型

- `X`：表示排它锁
- `S`：表示共享锁

### 2.5 trace 文件命名

首次执行 dump 操作后将生成与会话ID（sid）一一对应的 trace 文件，默认文件名格式为 `{dbname}yas{sid}.trc`。

> **注意**：由于会话ID允许重复使用，当相同ID的新会话第一次 dump 且该ID对应 trace 文件已存在时，不会创建新文件，只会继续追加写入。

### 2.6 死锁告警事件（依据官方告警事件文档）

当死锁发生时，数据库会选择死锁环中的一个会话返回 error，记录告警日志。死锁非数据库内部错误，一般由业务逻辑引起。涉及三类死锁：
- **事务死锁**：事务修改相同的数据产生并发等待
- **Xslot 死锁**：页面内事务槽位（Xslot）资源不足时产生事务等待
- **表锁死锁**：事务之间对表加共享锁与排他锁时产生事务等待

---

## 三、Deadlock graph 解析（历史死锁分析的主要输入）

### 3.1 Deadlock graph 结构（依据官方文档示例）

```
Deadlock graph:
 -----------Blocker(s)------------ -----------Waiter(s)-------------
 Resource Name instId session holds waits serial instId session holds waits serial
 TX-0031344A-00000001 0      25 X 3      0      22 X 4
 TX-0030344A-00000001 0      22 X 4      0      25 X 3
 ----- Information for waiting sessions -----
 instId 0 Session 22:
 sid: 22 serial: 4 user: SYS
 current SQL:
 UPDATE t1 SET a = 3 WHERE b = :B0
 bind params:
 4
 instId 0 SESSION 25:
 sid: 25 serial: 3 USER: SYS
 CURRENT SQL:
 UPDATE t1 SET a = 1 WHERE b = :B0
 bind params:
 2
 ----- END OF information FOR waiting sessions -----
```

### 3.2 字段解读

| 字段 | 含义 | 解读提示 |
|------|------|---------|
| `Resource Name` | 锁资源标识 | `TM-XXXX-XXXX` 表锁（object id）/ `TX-XXXX-XXXX` 事务锁与 xslot 锁（xext+xnode+xsn） |
| `instId` | 实例ID | 共享集群 / 分布式环境下的实例标识 |
| `session` | 会话ID（SID） | 死锁参与会话 |
| `holds` | 持有的锁类型 | `X` 排它锁 / `S` 共享锁 |
| `waits` | 等待的锁类型 | `X` 排它锁 / `S` 共享锁 |
| `serial` | 会话序列号（SERIAL#） | 与 SID 共同唯一标识会话 |
| `Blocker(s)` | 资源持有者 | 持有该资源导致他人等待的会话 |
| `Waiter(s)` | 资源请求者 | 等待该资源的会话 |
| `user` | 会话用户 | waiting sessions 段中的会话用户 |
| `current SQL` | 当前执行的 SQL | waiting sessions 段中的 SQL 语句 |
| `bind params` | 绑定参数实际值 | **23.4.8+ 版本支持**（按 2000 字节上限输出）；**23.4.14+** 可通过隐藏参数 `_ENABLE_DEADLOCK_PARAM`（默认开启）控制。trace 未出现 `bind params` 不得直接推断"SQL 没有绑定变量" |

### 3.3 解析要点

- **Blocker / Waiter 配对**：同一 `Resource Name` 行中，`Blocker(s)` 列对应的会话持有该资源，`Waiter(s)` 列对应的会话等待该资源。
- **闭环验证**：将每个会话的"持有 → 等待"关系连成有向边，验证是否形成闭环。例如官方示例中：
  - 会话 25 持有 `TX-0031344A-00000001`（X 锁），会话 22 等待该资源（X 锁）
  - 会话 22 持有 `TX-0030344A-00000001`（X 锁），会话 25 等待该资源（X 锁）
  - 依赖环：会话25 →(等待)→ TX-0030344A →(持有)→ 会话22 →(等待)→ TX-0031344A →(持有)→ 会话25 ⇒ 闭环死锁
- **TM 资源**：`TM-XXXX-XXXX` 的 `XXXX-XXXX` 为表对象 ID，可结合 `DBA_OBJECTS` / `V$LOCKED_OBJECT.OBJECT_ID` 辅助确认涉及的具体表（仅作当前状态补充，不冒充历史现场）。
- **TX 资源**：`TX-XXXX-XXXX` 的 `xext` / `xnode` / `xsn` 组件可对应 `V$TRANSACTION.XEXT` / `XNODE` / `XSN` 与 `V$LOCKED_OBJECT.XEXT` / `XNODE` / `XSN`，用于辅助关联当前事务（仅作当前状态补充；若历史事务已结束，当前视图中将无法匹配）。

---

## 四、当前状态只读辅助查询（仅作补充，不冒充历史现场）

> **边界声明**：以下视图只反映**当前**数据库状态。如果死锁已经被数据库检测并打破，当时的等待关系可能已经消失。**不得拿当前锁状态冒充历史死锁发生时的状态**。历史死锁分析应优先依赖用户提供的 `deadlock_trace_text`。

### 4.1 V$LOCK —— 当前所有锁信息

> **依据 YashanDB 官方文档**：`V$LOCK` 显示当前所有锁的信息。**`LMODE` / `REQUEST` 为 `VARCHAR(32)` 字符串类型**，取值为 `TS` / `TX` / `ROW` / `KEY` / `SLICE_S` / `SLICE_X`，**不是数值型**（与某些其他数据库的数值锁模式不同，不得套用数值解释）。**依据官方 V$LOCK 文档，取值不包含 `UL_S_MODE` / `UL_X_MODE`**（用户锁模式 `UL_S_MODE` / `UL_X_MODE` 属于 `DBMS_LOCK` 包范畴，不得据此推断 `V$LOCK.LMODE` / `REQUEST` 存在该取值）。

| 字段 | 类型 | 说明 |
|------|------|------|
| `SID` | SMALLINT | 会话ID |
| `ID1` | BIGINT | 锁的标识符。会话持有的锁：表锁记录表ID，行锁/键值锁/列表行锁记录所在页面ID；会话等待的锁：表锁记录表ID，行锁/键值锁/列表行锁记录持有该锁的事务ID |
| `ID2` | BIGINT | 锁的标识符。会话持有的行锁记录该行对应的 Xslot ID；其他情况为空 |
| `LMODE` | VARCHAR(32) | 会话持有的锁类型：`TS`(共享表锁) / `TX`(排他表锁) / `ROW`(行锁) / `KEY`(键值锁) / `SLICE_S` / `SLICE_X` |
| `REQUEST` | VARCHAR(32) | 会话等待的锁类型：取值范围同 `LMODE` |

> **注意命名差异**：`V$LOCK.LMODE` 中的 `TX` 表示"排他表锁"，与 Deadlock graph 中 `TX-XXXX-XXXX` 资源标识（事务锁与 xslot 锁资源）**语义不同**，二者各自按官方定义解释，不混淆。

```sql
-- 当前锁持有与等待概览
SELECT SID,
       ID1,
       ID2,
       LMODE,
       REQUEST
FROM   V$LOCK
ORDER BY SID;
```

```sql
-- 当前存在等待的会话（REQUEST 非空表示正在等待锁）
SELECT SID,
       ID1,
       ID2,
       LMODE,
       REQUEST
FROM   V$LOCK
WHERE  REQUEST IS NOT NULL
ORDER BY SID;
```

### 4.2 V$LOCKED_OBJECT —— 当前对象锁信息

> **依据 YashanDB 官方文档**：`V$LOCKED_OBJECT` 显示当前所有对象锁的信息。

| 字段 | 类型 | 说明 |
|------|------|------|
| `XEXT` | SMALLINT | 当前事务对应的事务区编号 |
| `XNODE` | SMALLINT | 当前事务在对应事务区内的编号 |
| `XSN` | INTEGER | 当前事务的版本号 |
| `OBJECT_ID` | BIGINT | 表的ID |
| `SESSION_ID` | SMALLINT | 会话ID |
| `LMODE` | VARCHAR(8) | 会话持有的锁类型：`TS`(共享表锁) / `TX`(排他表锁) / `NONE`(等待表锁) |

```sql
-- 当前被锁对象及会话（结合 DBA_OBJECTS 获取对象名）
SELECT LO.SESSION_ID,
       LO.XEXT,
       LO.XNODE,
       LO.XSN,
       LO.OBJECT_ID,
       LO.LMODE,
       AO.OWNER,
       AO.OBJECT_NAME,
       AO.OBJECT_TYPE
FROM   V$LOCKED_OBJECT LO
LEFT   JOIN DBA_OBJECTS AO ON AO.OBJECT_ID = LO.OBJECT_ID
ORDER BY LO.SESSION_ID;
```

### 4.3 V$TRANSACTION —— 当前事务汇总信息

> **依据 YashanDB 官方文档**：`V$TRANSACTION` 显示事务汇总信息。

| 字段 | 类型 | 说明 |
|------|------|------|
| `XID` | BIGINT | 事务的全局ID |
| `SID` | INTEGER | 该事务绑定的会话ID |
| `XRMID` | INTEGER | 该事务的XRM ID |
| `XEXT` | INTEGER | 当前事务对应的事务区编号 |
| `XNODE` | INTEGER | 当前事务在对应事务区内的编号 |
| `XSN` | INTEGER | 当前事务的版本号 |
| `STATUS` | VARCHAR(8) | 事务状态：`IDLE` / `OPEN` / `PHASE1` / `END` |
| `RESIDUAL` | VARCHAR(8) | 事务是否在后台线程等待回滚：`TRUE` / `FALSE` |
| `USED_UBLK` | INTEGER | 事务使用的undo block数量 |
| `START_DATE` | DATE | 事务启动时间 |
| `ISOLATION_LEVEL` | VARCHAR(32) | 隔离级别 |
| `START_SCN` | BIGINT | 事务启动时的scn |

```sql
-- 当前事务与关联会话
SELECT XID,
       SID,
       XEXT,
       XNODE,
       XSN,
       STATUS,
       RESIDUAL,
       USED_UBLK,
       START_DATE,
       ISOLATION_LEVEL,
       START_SCN
FROM   V$TRANSACTION
ORDER BY START_DATE;
```

> **TX 资源关联提示**：Deadlock graph 中 `TX-XXXX-XXXX` 资源的 `xext` / `xnode` / `xsn` 组件可对应本视图的 `XEXT` / `XNODE` / `XSN`，用于辅助确认当前是否仍存在与历史死锁相关的事务。**但若历史事务已结束，当前视图将无法匹配**，此时不得声称"历史死锁事务仍存在"。

### 4.4 V$SESSION —— 当前会话信息

> **依据 YashanDB 官方文档**：`V$SESSION` 显示当前所有会话信息。

```sql
-- 当前会话状态（含事务ID、等待锁、等待事件、当前SQL）
SELECT SID,
       SERIAL#,
       XID,
       LOCKWAIT,
       USERNAME,
       STATUS,
       TYPE,
       SQL_ID,
       PREV_SQL_ID,
       WAIT_EVENT,
       WAIT_CLASS,
       EXEC_START_TIME,
       LOGON_TIME,
       IP_ADDRESS,
       PROGRAM,
       OSUSER,
       MACHINE,
       PROCESS
FROM   V$SESSION
WHERE  TYPE = 'USER'
ORDER BY SID;
```

> **版本兼容说明**：
> - `V$SESSION.LAST_CALL_ET`（会话最近一次调用的执行时间，单位：秒）依据 YashanDB 官方 Release Notes，自 **23.4.14** 小版本起在 `V$SESSION` 中提供；更早的小版本可能不存在该字段。若字段不存在，应保守回退为基于 `EXEC_START_TIME` 进行辅助判断，不使用未经确认的计算语法。
> - 其他字段（如 `SQL_STATE_TIME` 等）在不同小版本中含义或可见性可能存在差异，使用前应通过 `DESC V$SESSION` 在目标实例确认。

```sql
-- 按 sid 精确查询当前会话状态（sid 参数提供时）
SELECT SID,
       SERIAL#,
       XID,
       LOCKWAIT,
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
WHERE  SID = :sid;
```

### 4.5 V$SQL / V$SQLAREA —— SQL 文本与统计

```sql
-- 按 SQL_ID 查询 SQL 文本与统计（sql_id 参数提供时）
SELECT SQL_ID,
       SQL_FULLTEXT,
       EXECUTIONS,
       ELAPSED_TIME,
       CPU_TIME,
       DISK_READS,
       BUFFER_GETS,
       PARSE_CALLS
FROM   V$SQLAREA
WHERE  SQL_ID = :sql_id;
```

> **注**：`V$SQL` / `V$SQLAREA` 字段以目标实例版本为准。若死锁 trace 中的 `current SQL` 已提供完整文本，应优先以 trace 中的 SQL 为准；`V$SQL` / `V$SQLAREA` 仅作执行统计补充（若 SQL 已老化出共享池则可能无法查询到）。

---

## 五、死锁等待环重建方法

```
1. 从 Deadlock graph 提取每个 Resource Name 的 Blocker 与 Waiter：
   - Resource R1: Blocker = 会话A (holds X/S), Waiter = 会话B (waits X/S)
   - Resource R2: Blocker = 会话B (holds X/S), Waiter = 会话A (waits X/S)

2. 构建"持有 → 等待"有向边：
   - 会话A 持有 R1, 等待 R2  →  A --等待--> R2 --持有--> B
   - 会话B 持有 R2, 等待 R1  →  B --等待--> R1 --持有--> A

3. 验证闭环：
   A --等待--> R2 --持有--> B --等待--> R1 --持有--> A  ⇒ 闭环死锁

4. 多资源 / 多会话场景：逐边还原依赖关系，确认是否存在至少一个闭环。
   若 Deadlock graph 中存在多行 Resource Name，需逐一配对 Blocker/Waiter。

5. 结合 waiting sessions 的 current SQL 与 bind params：
   - 根据 SQL 条件（WHERE / UPDATE 范围）与资源类型推断加锁对象
   - TM 资源 → 表级锁冲突（结合 object id 确认具体表）
   - TX 资源 → 事务锁 / xslot 锁冲突（结合 xext/xnode/xsn 确认具体事务）
   - 绑定参数不同可能指向不同记录，但仍需结合 SQL 条件与锁资源综合判断
```

> **诊断原则**：不要根据单一现象直接判断根因。两条 UPDATE 出现在死锁中，不等于 SQL 写法一定错误；TM 资源不直接等同于某一种业务根因；TX 资源不直接等同于"长事务"；某会话是 blocker，不代表它一定是业务责任方；绑定参数不同可能指向不同记录，但仍需结合 SQL 条件与锁资源判断。

---

## 六、根因分析与规避建议（参考，不执行）

### 6.1 常见死锁模式与规避方向（参考，需结合场景确认）

| 模式 | 典型特征 | 规避方向（建议，不执行） |
|------|---------|----------------------|
| 双向更新 / 加锁顺序不一致 | Deadlock graph 中 TX 资源成环（两会话以不同顺序更新相同多行 / 多表） | 统一资源访问顺序（如按主键排序后更新） |
| 并发修改相同数据 | Deadlock graph 中 TX 资源成环，current SQL 均为 UPDATE / DELETE 相同条件 | 收敛事务范围、缩短事务持有时间、评估业务并发模型 |
| Xslot 不足 | Deadlock graph 中 TX 资源（xslot 锁）成环，高并发修改同一表 | 评估 INITRANS / 事务槽位配置（交由参数调优类 Skill） |
| 表锁冲突 | Deadlock graph 中 TM 资源成环，holds/waits 为 S/X | 检查业务是否对表显式加锁或存在 DDL 与 DML 并发 |
| 唯一索引并发插入冲突 | 唯一索引 INSERT 时，重复值正被其他未提交事务操作可能出现 key xact wait（**仅锁等待，不等于死锁**）；只有当 Deadlock graph / trace 中进一步确认形成等待闭环时，才判定为死锁 | 评估 INSERT 处理策略（业务层）；未形成闭环时按 lock wait 处理，不作为死锁 |

> **判定原则（再次强调）**：
> - **普通锁等待（lock wait）≠ 死锁**：例如 key xact wait、行锁等待、TX 等待本身只是锁等待，不等同于死锁。
> - **等待闭环（在 Deadlock graph / trace 中确认形成环）= 死锁**：必须重建等待环并验证闭环后才能判定为死锁。
> - 不得仅凭"两个会话都执行 INSERT 相同唯一键""存在 key xact wait"或"V$LOCK 中存在 REQUEST 非空"就直接判定为死锁。

### 6.2 输出时明确区分

- **事实证据**：trace 中明确记录的资源标识、会话 SID / SERIAL#、holds / waits 锁类型、current SQL、bind params
- **推断**：基于资源类型与 SQL 条件的加锁顺序 / 根因推断（需标注为"推断"，并说明依据）
- **待确认信息**：trace 未提供或当前视图无法印证的信息（如早期版本无 bind params、历史事务已结束无法在 V$ 中匹配、对象元数据需进一步确认等）

### 6.3 优化方向（交由其他专项 Skill 执行，本 Skill 不执行修改）

- SQL 改写 / 加锁顺序统一 → 交由 SQL 改写类 Skill
- 索引设计（减少锁覆盖范围） → 交由索引设计类 Skill
- 事务收敛 / 并发模型调整 → 业务侧评估
- 事务槽位 / 参数调优 → 交由参数调优类 Skill
- 长事务治理 → 交由事务治理类 Skill

---

## 七、版本兼容说明

> **依据 YashanDB 官方 Release Notes**：YashanDB 23.4 各小版本字段与能力可能存在差异，本 Skill 不假设所有小版本完全一致。

- **23.4.8 增强（版本号 v23.4.8.100，发版日期 2026-04-17）**：依据官方 Release Notes，**23.4.8 新增死锁日志绑定参数输出功能**。当 SMON 后台线程检测到死锁发生时，系统会自动捕获引发死锁的 SQL 语句中的绑定参数值，以及相关会话信息，并按 **2000 字节的上限**输出。用户能在死锁日志中获取绑定参数的实际值（而非仅占位符），以及死锁发生时的会话 ID（SID）、序列号（SERIAL#）等会话上下文信息。
- **23.4.14 进一步增强**：依据官方 Release Notes，**23.4.14 对死锁日志诊断进一步增强**，绑定参数日志输出支持配置开启或关闭，**默认开启**。官方提供隐藏参数 **`_ENABLE_DEADLOCK_PARAM`** 用于指定是否开启死锁日志绑定参数打印。因此即使在 ≥ 23.4.14 的版本上，trace 中未出现 `bind params` 也可能是因为该参数被关闭，而非"SQL 没有绑定变量"。
- **诊断逻辑（绑定参数）**：
  - **版本 < 23.4.8**：日志可能不具备绑定参数实际值输出能力
  - **版本 ≥ 23.4.8**：版本具备绑定参数输出能力
  - **版本 ≥ 23.4.14**：即使版本支持，该能力仍可能被 `_ENABLE_DEADLOCK_PARAM` 配置关闭
  - **任何情况下**：trace 未出现 `bind params`，都不得直接推断"SQL 没有绑定变量"，只能说明"当前 trace 未提供绑定参数实际值"
- **隐藏参数安全边界**：本 Skill 仅说明 `_ENABLE_DEADLOCK_PARAM` 的配置事实，**不得修改 `_ENABLE_DEADLOCK_PARAM`**，不得执行任何隐藏参数变更，不得通过 `ALTER SYSTEM SET` 修改该参数。
- **V$SESSION.LAST_CALL_ET 版本差异**：依据官方 Release Notes，该字段自 **23.4.14** 起在 `V$SESSION` 中提供；低于该版本应回退使用 `EXEC_START_TIME` 进行辅助判断。
- **其他字段差异**：如某视图或字段存在版本差异，应明确适用条件，使用前通过 `DESC` 在目标实例确认，无法确认则不使用。
- 如后续小版本存在进一步增强，以官方文档为准。

---

## 异常处理
- **用户未提供死锁 trace 文本**：仅能查询当前 `V$LOCK` / `V$SESSION` / `V$TRANSACTION` 等动态视图分析当前锁状态，**必须明确能力限制**：不得声称已还原历史死锁。提示用户：死锁 trace 由 SMON 自动 dump 到对应会话 trace 文件（默认文件名 `{dbname}yas{sid}.trc`），需由具备权限的运维人员获取后通过 `deadlock_trace_text` 参数提供；本 Skill **不自动执行 `ALTER SYSTEM DUMP`**（死锁 dump 本身无法手工触发）。
- **死锁 trace 文本不完整 / 格式异常**：按可解析部分分析，缺失部分（如无 bind params、无 waiting sessions 段）明确提示，不影响其余部分解读。trace 未出现 `bind params` 时，明确说明"当前 trace 未提供绑定参数实际值"（可能因版本 < 23.4.8、或 ≥ 23.4.14 时 `_ENABLE_DEADLOCK_PARAM` 被关闭），不得直接推断"SQL 没有绑定变量"，**不修改 `_ENABLE_DEADLOCK_PARAM`**。
- **Deadlock graph 中无法形成闭环**：明确提示未检测到闭环，可能 trace 不完整或为非典型死锁，列出已解析的持有 / 等待关系，标注为"待确认"。
- **当前 V$ 视图无法匹配历史死锁事务**：若历史事务已结束，`V$TRANSACTION` / `V$LOCKED_OBJECT` 中将无法匹配对应的 `XEXT` / `XNODE` / `XSN`，此时明确说明"历史事务已结束，当前视图无法印证"，不得用当前状态冒充历史死锁现场。
- **`V$SESSION.LAST_CALL_ET` 字段不存在**（版本 < 23.4.14）：回退使用 `EXEC_START_TIME` 进行辅助判断，不使用未经确认的计算语法。
- **视图 / 字段不存在**：使用前通过 `DESC` 在目标实例确认，无法确认则不使用，不杜撰不存在的字段。
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 本技能仅做 trace 解析与只读查询诊断，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出：输入来源确认（路径 A trace 解析 / 路径 B 仅当前状态 / 无输入提示）、死锁发生时间（trace 有提供时）、死锁参与会话（SID / SERIAL# / user）、Deadlock graph 解读（Resource Name / Blocker / Waiter / holds / waits / 锁类型）、current SQL 与 bind params（版本支持且未关闭时）、死锁等待环重建（有向边 + 闭环验证）、当前锁状态补充（如仍存在，仅作补充）、根因分析（事实 / 推断 / 待确认分离）、优化与规避方向（指向其他专项 Skill）、无法确认的信息清单，全程不执行任何变更操作，不输出自动解锁或自动 KILL 的执行操作。
