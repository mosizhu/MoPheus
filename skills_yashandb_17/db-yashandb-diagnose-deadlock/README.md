# YashanDB 死锁诊断 说明文档

## 能力简介
本技能为**严格只读**的诊断分析技能，解析用户已提供的死锁 trace / Deadlock graph（由 YashanDB 后台线程 SMON 自动检测死锁并 dump 到对应会话 trace 文件，**无法手工触发 dump**），识别死锁参与会话、资源持有者 Blocker / 资源请求者 Waiter、锁资源、持有锁 / 请求锁、SQL 与绑定参数，重建死锁等待环，并结合只读锁 / 事务 / 会话视图进行当前状态辅助诊断，输出死锁根因分析与规避建议。

**关键安全约束**：
- `safe_level = query`，仅做 trace 解析与只读查询诊断，不执行任何变更；
- **不执行 `ALTER SYSTEM DUMP`**（dump 涉及磁盘写；且依据官方文档，死锁信息无法手工通过 SQL 语句转储，只能在检测到死锁时自动触发）；
- **不 KILL SESSION**、**不 COMMIT / ROLLBACK**、**不修改事务 / 锁超时参数 / 数据库参数**、**不执行 DDL / DML**、**不自动解锁**、**不自动重试业务事务**；
- **历史死锁与当前状态边界**：`deadlock_trace_text` 是历史死锁深度分析的主要输入；`V$LOCK` / `V$SESSION` / `V$TRANSACTION` 等动态视图只反映当前状态，若死锁已被数据库检测并打破，当时的等待关系可能已经消失，**不得拿当前锁状态冒充历史死锁发生时的状态**。

## 适用场景
- 发生死锁后的根因分析（用户提供死锁 trace / Deadlock graph）
- Deadlock graph 解读：识别 Blocker / Waiter / 资源 / 持有锁 / 请求锁 / SQL / 绑定参数
- 死锁等待环重建与闭环验证
- 加锁顺序不一致 / 并发冲突导致的死锁诊断
- 当前仍存在的锁等待 / 事务状态辅助确认（仅作当前状态补充）

## 触发话术
- "帮我分析一下这次 YashanDB 死锁的原因"
- "分析一下这个死锁 trace / Deadlock graph"
- "为什么这两个事务会死锁"
- "帮我重建死锁等待环"
- "这个死锁的根因是什么，怎么避免"
- "YashanDB 死锁日志里的 bind params 怎么解读"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 |  | YashanDB 实例地址（host:port），用于上下文与当前状态只读辅助查询 |
| deadlock_trace_text | string | 否 |  | 用户已自行获取的死锁 trace 文本内容（含 Deadlock graph 与 waiting sessions 信息，本 Skill 负责解析分析，不自动执行 ALTER SYSTEM DUMP 获取）；**作为历史死锁深度分析的主要输入** |
| sid | integer | 否 | 0 | 会话ID（可选，用于当前锁 / 事务 / 会话状态辅助查询；仅反映当前状态，不能冒充历史死锁现场） |
| sql_id | string | 否 |  | SQL_ID（可选，用于从 V$SQL / V$SQLAREA 查询死锁相关 SQL 的文本与统计作为辅助补充） |

## 输出示例
```
=== 输入来源确认 ===
输入模式：死锁 trace 解析（用户提供 deadlock_trace_text）
提示：历史死锁分析优先依赖 trace 内容；当前 V$ 视图仅作状态补充，不冒充历史现场

=== Deadlock graph 解读 ===
Resource 1: TX-0031344A-00000001（事务锁与 xslot 锁资源，xext=00 / xnode=31 / xsn=344A）
  Blocker: instId=0 session=25 serial=3 holds=X
  Waiter:  instId=0 session=22 serial=4 waits=X
Resource 2: TX-0030344A-00000001（事务锁与 xslot 锁资源，xext=00 / xnode=30 / xsn=344A）
  Blocker: instId=0 session=22 serial=4 holds=X
  Waiter:  instId=0 session=25 serial=3 waits=X

=== 死锁参与会话 ===
会话 22: sid=22 serial=4 user=SYS
  current SQL: UPDATE t1 SET a = 3 WHERE b = :B0
  bind params: 4
会话 25: sid=25 serial=3 user=SYS
  current SQL: UPDATE t1 SET a = 1 WHERE b = :B0
  bind params: 2

=== 死锁等待环重建 ===
会话25 持有 TX-0031344A → 会话22 等待 TX-0031344A
会话22 持有 TX-0030344A → 会话25 等待 TX-0030344A
依赖环：会话25 --等待--> TX-0030344A --持有--> 会话22 --等待--> TX-0031344A --持有--> 会话25
结论：形成闭环 ⇒ 死锁（已由 SMON 检测并打破，选择其中一个会话返回错误）

=== 根因分析（事实 / 推断 / 待确认分离） ===
[事实] 两个会话分别持有不同的 TX 事务锁资源，且互相等待对方持有的资源，形成闭环
[事实] 两条 current SQL 均为对 t1 表的 UPDATE，绑定参数分别为 4 和 2（指向不同记录）
[推断] 两会话以不同顺序更新 t1 表的不同行，加锁顺序不一致导致事务锁互相等待（推断依据：Deadlock graph 中 TX 资源成环 + 两条 UPDATE 不同绑定参数；注意：仅凭 key xact wait / 锁等待本身不能判定为死锁，需在 Deadlock graph 中确认形成闭环）
[待确认] 具体被更新的行与加锁时序需结合业务逻辑进一步确认

=== 优化与规避方向（参考，不执行） ===
- 统一资源访问顺序（如按主键排序后更新）→ 业务侧评估 / SQL 改写类 Skill
- 收敛事务范围、缩短事务持有时间 → 业务侧评估
- 索引设计（减少锁覆盖范围）→ 索引设计类 Skill
- 长事务治理 → 事务治理类 Skill

=== 无法确认的信息 ===
- 历史死锁事务是否仍存在：需查 V$TRANSACTION，若历史事务已结束则当前视图无法匹配
- 死锁发生精确时间：trace 中未提供时无法确认
```

## 安全边界
- 安全等级为 `query`（只读安全），仅做 trace 解析与只读查询诊断。
- **不执行 `ALTER SYSTEM DUMP`**（dump 涉及磁盘写；且依据官方文档，死锁信息无法手工通过 SQL 语句转储，只能在检测到死锁时自动触发）。
- 不手动制造死锁、不执行 `LOCK TABLE`、不执行 `DBMS_LOCK.REQUEST / CONVERT / RELEASE` 等主动锁操作。
- **不 KILL SESSION**（不执行 `ALTER SYSTEM KILL SESSION` / `DISCONNECT SESSION`）、不强制终止 blocker / waiter。
- **不执行 `COMMIT` / `ROLLBACK`**，不修改事务。
- 不修改锁超时参数 / 数据库参数 / 隐藏参数（不修改 `_ENABLE_DEADLOCK_PARAM`，不执行任何 `ALTER SYSTEM SET` 隐藏参数变更；本 Skill 仅说明该参数的配置事实）、不执行 DDL / DML。
- **不自动修复死锁**、**不自动重试业务事务**。
- 不调用其他 Skill、不终止会话、单次执行耗时 ≤3s，无第三方依赖、无外部资源引用。

## 禁用场景
- 不执行 `ALTER SYSTEM DUMP`（死锁 dump 本身无法手工触发）
- 不 KILL SESSION / 不强制终止 blocker / waiter
- 不 COMMIT / ROLLBACK / 不修改事务
- 不修改锁超时参数 / 数据库参数 / 隐藏参数（不修改 `_ENABLE_DEADLOCK_PARAM`）
- 不执行 DDL / DML
- 不自动解锁 / 不自动重试业务事务
- 不做长时间锁等待专项诊断（交由锁等待诊断类 Skill）
- 不把普通 lock wait（如 key xact wait）直接判定为 deadlock；只有 trace / Deadlock graph 中确认形成等待闭环时才判定为死锁
- 不做综合性能诊断 / 慢 SQL 分析 / AWR / ASH 分析（交由对应专项 Skill）
- 不创建 / 删除索引、不刷新统计信息、不执行 SQL 改写
- 不调用其他 Skill

## YashanDB 技术依据
本技能所用死锁机制、trace 格式、视图与字段均来源于 YashanDB 官方文档（23.4 版本）：

### 死锁自动检测与 dump 机制（来源：数据库管理 - 故障诊断 - dump - 死锁检测诊断数据）
- YashanDB 提供死锁自动检测机制，**后台线程 SMON 会定时检测是否发生死锁**。
- 若检测到死锁，会**自动**将死锁环信息 dump 到对应的 trace 文件中。
- 当数据库后台线程检测到出现死锁时，会选择死锁环中的**某一个会话返回相应报错**，同时自动 dump 对应的死锁信息到**该会话对应的 trace 文件**中。
- **死锁信息无法手动通过 SQL 语句转储**，只能在检测到死锁时自动触发。
- trace 文件默认文件名格式为 `{dbname}yas{sid}.trc`。

### 死锁环信息内容
死锁环信息包括：资源标识、资源持有者、资源请求者、死锁会话ID、会话用户、会话执行的 SQL 语句以及 SQL 语句的绑定参数具体值等。

### 资源标识（依据 YashanDB 官方定义，不套用 Oracle / MySQL 解释）
| 资源标识 | 含义 | 标识编码 |
|---------|------|---------|
| `TM-XXXX-XXXX` | 表锁资源 | `XXXX-XXXX` 为 object id，即表对象 ID |
| `TX-XXXX-XXXX` | 事务锁与 xslot 锁资源 | `XXXX-XXXX` 为 `xext`（前两位16进制数）+ `xnode`（中间两位16进制数）+ `xsn`（后四位16进制数） |

### 锁类型
- `X`：排它锁
- `S`：共享锁

### 死锁告警事件（来源：参考手册 - 告警事件）
当死锁发生时，数据库会选择死锁环中的一个会话返回 error，记录告警日志。死锁非数据库内部错误，一般由业务逻辑引起。涉及三类：事务死锁（事务修改相同数据产生并发等待）、Xslot 死锁（页面内事务槽位资源不足）、表锁死锁（事务间对表加 S/X 锁）。

### 只读辅助视图（来源：参考手册 - 系统视图 - 动态性能视图）

#### V$LOCK（显示当前所有锁的信息）
| 字段 | 类型 | 说明 |
|------|------|------|
| SID | SMALLINT | 会话ID |
| ID1 | BIGINT | 锁的标识符（表锁记录表ID；行锁/键值锁记录页面ID或持有锁的事务ID） |
| ID2 | BIGINT | 锁的标识符（持有的行锁记录 Xslot ID；其他为空） |
| LMODE | VARCHAR(32) | 会话持有的锁类型：`TS`(共享表锁) / `TX`(排他表锁) / `ROW`(行锁) / `KEY`(键值锁) / `SLICE_S` / `SLICE_X` |
| REQUEST | VARCHAR(32) | 会话等待的锁类型：取值范围同 `LMODE` |

> **重要**：`V$LOCK.LMODE` / `REQUEST` 为 **VARCHAR 字符串类型**，取值为 `TS` / `TX` / `ROW` / `KEY` / `SLICE_S` / `SLICE_X`，**不是数值型**，不得套用其他数据库的数值锁模式解释。**依据官方 V$LOCK 文档，取值不包含 `UL_S_MODE` / `UL_X_MODE`**（用户锁模式属 `DBMS_LOCK` 包范畴，不得据此推断 `V$LOCK.LMODE` / `REQUEST` 存在该取值）。其中 `LMODE = TX` 表示"排他表锁"，与 Deadlock graph 中 `TX-XXXX-XXXX` 资源标识（事务锁与 xslot 锁资源）**语义不同**，各自按官方定义解释，不混淆。

#### V$LOCKED_OBJECT（显示当前所有对象锁的信息）
| 字段 | 类型 | 说明 |
|------|------|------|
| XEXT | SMALLINT | 当前事务对应的事务区编号 |
| XNODE | SMALLINT | 当前事务在对应事务区内的编号 |
| XSN | INTEGER | 当前事务的版本号 |
| OBJECT_ID | BIGINT | 表的ID |
| SESSION_ID | SMALLINT | 会话ID |
| LMODE | VARCHAR(8) | 会话持有的锁类型：`TS`(共享表锁) / `TX`(排他表锁) / `NONE`(等待表锁) |

#### V$TRANSACTION（显示事务汇总信息）
关键字段：`XID`(事务全局ID) / `SID`(绑定会话ID) / `XRMID` / `XEXT`(事务区编号) / `XNODE`(事务区内编号) / `XSN`(事务版本号) / `STATUS`(IDLE/OPEN/PHASE1/END) / `RESIDUAL`(是否后台等待回滚) / `USED_UBLK`(undo block数) / `START_DATE`(事务启动时间) / `ISOLATION_LEVEL`(隔离级别) / `START_SCN`(启动scn) 等。

#### V$SESSION（显示当前所有会话信息）
关键字段：`SID` / `SERIAL#` / `XID`(当前事务ID) / `LOCKWAIT`(等待锁ID) / `WAIT_EVENT` / `WAIT_CLASS` / `USERNAME` / `STATUS`(ACTIVE/INACTIVE/KILLED) / `SQL_ID` / `PREV_SQL_ID` / `TYPE`(USER/BACKGROUND) / `EXEC_START_TIME` / `LOGON_TIME` / `IP_ADDRESS` / `PROGRAM` / `OSUSER` / `MACHINE` / `PROCESS` 等。

> **版本兼容说明**：`V$SESSION.LAST_CALL_ET`（会话最近一次调用的执行时间，单位：秒）依据 YashanDB 官方 Release Notes，自 **23.4.14** 小版本起提供；更早的小版本可能不存在该字段，应保守回退为基于 `EXEC_START_TIME` 进行辅助判断。

#### V$SQL / V$SQLAREA（SQL 文本与执行统计）
关键字段：`SQL_ID` / `SQL_TEXT` / `SQL_FULLTEXT` / `EXECUTIONS` / `ELAPSED_TIME` / `CPU_TIME` / `DISK_READS` / `BUFFER_GETS` / `PARSE_CALLS` 等。若死锁 trace 中已提供 `current SQL` 完整文本，应优先以 trace 为准。

## 版本兼容说明
依据 YashanDB 官方 Release Notes，YashanDB 23.4 各小版本字段与能力可能存在差异，本技能不假设所有小版本完全一致。

- **23.4.8 增强（版本号 v23.4.8.100，发版日期 2026-04-17）**：依据官方 Release Notes，**23.4.8 新增死锁日志绑定参数输出功能**。当 SMON 后台线程检测到死锁发生时，系统会自动捕获引发死锁的 SQL 语句中的绑定参数值，以及相关会话信息，并按 **2000 字节的上限**输出。用户能在死锁日志中获取绑定参数的实际值（而非仅占位符），以及死锁发生时的 SID / SERIAL# 等会话上下文信息。
- **23.4.14 进一步增强**：依据官方 Release Notes，**23.4.14 对死锁日志诊断进一步增强**，绑定参数日志输出支持配置开启或关闭，**默认开启**。官方提供隐藏参数 **`_ENABLE_DEADLOCK_PARAM`** 用于指定是否开启死锁日志绑定参数打印。因此即使在 ≥ 23.4.14 的版本上，trace 中未出现 `bind params` 也可能是因为该参数被关闭，而非"SQL 没有绑定变量"。
- **诊断逻辑（绑定参数）**：
  - 版本 < 23.4.8：日志可能不具备绑定参数实际值输出能力
  - 版本 ≥ 23.4.8：版本具备绑定参数输出能力
  - 版本 ≥ 23.4.14：即使版本支持，该能力仍可能被 `_ENABLE_DEADLOCK_PARAM` 配置关闭
  - **任何情况下**：trace 未出现 `bind params`，都不得直接推断"SQL 没有绑定变量"，只能说明"当前 trace 未提供绑定参数实际值"
- **隐藏参数安全边界**：本 Skill 仅说明 `_ENABLE_DEADLOCK_PARAM` 的配置事实，**不得修改 `_ENABLE_DEADLOCK_PARAM`**，不得执行任何隐藏参数变更，不得通过 `ALTER SYSTEM SET` 修改该参数。
- **V$SESSION.LAST_CALL_ET 版本差异**：依据官方 Release Notes，该字段自 **23.4.14** 起提供；低于该版本应回退使用 `EXEC_START_TIME` 进行辅助判断。
- 如后续小版本存在进一步增强，以官方文档为准。

## 历史死锁与当前状态的边界
本技能严格区分两类信息来源：

- **A. 历史死锁现场（用户提供 deadlock_trace_text）**：可以还原历史死锁环并分析当时的 SQL、会话、锁资源和绑定参数。历史死锁分析优先依赖 trace 内容。
- **B. 当前动态状态（V$LOCK / V$SESSION / V$TRANSACTION 等）**：只能反映当前数据库状态。如果死锁已经被数据库检测并打破，当时的等待关系可能已经消失。**不得拿当前锁状态冒充历史死锁发生时的状态**。

## 诊断原则
- 不根据单一现象直接判断根因：两条 UPDATE 出现在死锁中不等于 SQL 写法一定错误；TM 资源不直接等同于某一种业务根因；TX 资源不直接等同于"长事务"；某会话是 blocker 不代表它一定是业务责任方；绑定参数不同可能指向不同记录但仍需结合 SQL 条件与锁资源判断。
- 重建"会话 A 持有什么 → 正在等待什么 → 被哪个会话持有 → 会话 B 又等待什么 → 是否最终形成闭环"。
- 输出时明确区分：**事实证据** / **推断** / **需要进一步确认的信息**。

## 异常处理
- **用户未提供死锁 trace 文本**：仅能查询当前 `V$LOCK` / `V$SESSION` / `V$TRANSACTION` 等动态视图分析当前锁状态，**必须明确能力限制**：不得声称已还原历史死锁。提示用户：死锁 trace 由 SMON 自动 dump 到对应会话 trace 文件（默认文件名 `{dbname}yas{sid}.trc`），需由具备权限的运维人员获取后通过 `deadlock_trace_text` 参数提供；本 Skill **不自动执行 `ALTER SYSTEM DUMP`**（死锁 dump 本身无法手工触发）。
- **死锁 trace 文本不完整 / 格式异常**：按可解析部分分析，缺失部分明确提示，不影响其余部分解读。trace 未出现 `bind params` 时，明确说明"当前 trace 未提供绑定参数实际值"（可能因版本 < 23.4.8、或 ≥ 23.4.14 时 `_ENABLE_DEADLOCK_PARAM` 被关闭），不得直接推断"SQL 没有绑定变量"，**不修改 `_ENABLE_DEADLOCK_PARAM`**。
- **Deadlock graph 中无法形成闭环**：明确提示未检测到闭环，可能 trace 不完整或为非典型死锁，列出已解析的持有 / 等待关系，标注为"待确认"。
- **当前 V$ 视图无法匹配历史死锁事务**：若历史事务已结束，`V$TRANSACTION` / `V$LOCKED_OBJECT` 中将无法匹配对应的 `XEXT` / `XNODE` / `XSN`，此时明确说明"历史事务已结束，当前视图无法印证"，不得用当前状态冒充历史死锁现场。
- **`V$SESSION.LAST_CALL_ET` 字段不存在**（版本 < 23.4.14）：回退使用 `EXEC_START_TIME` 进行辅助判断，不使用未经确认的计算语法。
- **视图 / 字段不存在**：使用前通过 `DESC` 在目标实例确认，无法确认则不使用，不杜撰不存在的字段。
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。

## 版本记录
- v1.0.0（2026-08-20）：新建。YashanDB 死锁诊断只读分析，单一职责，不执行任何变更。依据官方文档确认死锁自动检测与 dump 机制（SMON 定时检测、自动 dump 到对应会话 trace 文件、无法手工触发）、Deadlock graph 格式（Resource Name / Blocker(s) / Waiter(s) / instId / session / serial / holds / waits / current SQL / bind params）、资源标识定义（TM-XXXX-XXXX 表锁对应 object id / TX-XXXX-XXXX 事务锁与 xslot 锁对应 xext+xnode+xsn，严格按 YashanDB 官方定义，不套用 Oracle / MySQL 解释）、只读辅助视图字段（V$LOCK 的 LMODE/REQUEST 为 VARCHAR 字符串 TS/TX/ROW/KEY/SLICE_S/SLICE_X，依据官方 V$LOCK 文档不包含 UL_S_MODE/UL_X_MODE；V$LOCKED_OBJECT、V$TRANSACTION、V$SESSION、V$SQL/V$SQLAREA）、trace 默认文件名格式 `{dbname}yas{sid}.trc`。严格区分历史死锁现场（trace）与当前动态状态（V$ 视图），不拿当前锁状态冒充历史死锁现场。处理 23.4.8 死锁日志绑定参数输出增强、23.4.14 `_ENABLE_DEADLOCK_PARAM`（默认开启）控制开关与 V$SESSION.LAST_CALL_ET 版本差异。不把普通 lock wait（如 key xact wait）直接判定为 deadlock，只有形成等待闭环时才判定为死锁。不修改 `_ENABLE_DEADLOCK_PARAM` 等隐藏参数。明确事实、推断与待确认项。
