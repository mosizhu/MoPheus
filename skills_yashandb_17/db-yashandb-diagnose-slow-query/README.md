# YashanDB 慢查询诊断 说明文档

## 能力简介
本技能为**严格只读**的诊断分析技能，在数据库侧直接分析 YashanDB 慢日志系统表 `SLOW_LOG$`（**直接含 `SQL_TEXT` / `SQL_FULLTEXT` / `SQL_PARAMS` 字段，无需关联 `V$SQLAREA` 即可取得完整 SQL**）与共享池视图（`V$SQLAREA` / `V$SQL`）定位慢 SQL，结合 `V$SQL_PLAN` 历史执行计划、`EXPLAIN` 预估执行计划、`V$SESSION` / `V$SESSION_WAIT` / `V$SESSION_EVENT` 等待事件分析慢 SQL 根因并产出诊断结论与优化方向建议。当 `SLOW_LOG_OUTPUT=FILE` 时，本技能不直接读取 `slow.log` 文件，仅明确提示慢日志位于 `slow.log` 由用户/运维从文件侧获取，并在数据库侧回退到 `V$SQLAREA` 等共享池视图诊断。

**关键安全约束**：
- `safe_level = query`，仅做查询与诊断，不执行任何变更；
- **AUTOTRACE 仅限解读用户已提供的输出**：YashanDB `AUTOTRACE` 会真正执行 DML，`ALTER SESSION SET statistics_level` / `SET AUTOTRACE` 会修改会话状态，本 Skill **不自动执行**这些操作，仅接收用户已自行获取的 AUTOTRACE 报告文本并解读；
- 若用户未提供 AUTOTRACE 报告，回退到 `EXPLAIN` 预估计划与 `V$SQL_PLAN` 历史计划路径。

## 适用场景
- 慢查询日志 / 共享池视图 TOP N 筛查与统计分析
- 指定 `SQL_ID` / SQL 文本的执行计划与等待事件深度诊断
- 识别全表扫描、索引失效、统计信息可能陈旧
- 资源争用（锁 / IO / 内存 / 网络）类慢 SQL 根因定位
- 用户已通过其他途径获取 AUTOTRACE 报告，需本 Skill 解读分析

## 触发话术
- "帮我查一下 YashanDB 的慢 SQL 有哪些"
- "分析一下这条 SQL 的执行计划"
- "为什么这条 SQL 跑得慢，根因是什么"
- "看看当前数据库有哪些慢会话"
- "这个 SQL_ID 走没走索引"
- "我有一份 AUTOTRACE 报告，帮我分析瓶颈"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 |  | YashanDB 实例地址（host:port） |
| sql_text | string | 否 |  | 待诊断的 SQL 语句（可选，用于 EXPLAIN 预估执行计划与谓词分析；本 Skill 不会真正执行该 SQL） |
| sql_id | string | 否 |  | 待诊断的 SQL_ID（可选，定位共享池 / 慢日志中的具体 SQL） |
| top_n | integer | 否 | 20 | TOP N 慢 SQL 数量 |
| autotrace_output | string | 否 |  | 用户已自行获取的 AUTOTRACE 报告文本（可选，本 Skill 仅解读，不自动执行 SQL 获取 AUTOTRACE） |

## 输出示例
```
=== 部署模式与慢日志配置（只读） ===
部署模式：单机部署 / 共享集群 / 分布式集群（非存算一体分布式集群）
ENABLE_SLOW_LOG = TRUE
SLOW_LOG_TIME_THRESHOLD = 1000 (ms)
SLOW_LOG_OUTPUT = TABLE

=== 慢 SQL TOP5（SLOW_LOG$ 按 QUERY_TIME） ===
1. SQL_ID: 3jd5aq4g9t7gf  USER_NAME: SYS  DB_NAME: test_base1
   START_TIME: 2022-11-18 20:51:30  QUERY_TIME: 2.31(s)  ROWS_SENT: 1
   SQL_FULLTEXT: select * from v$parameter where name = 'SLOW_LOG_SQL_MAX_LEN'
   SQL_PARAMS: (空)

=== 慢 SQL TOP5（V$SQLAREA - 累计耗时） ===
1. SQL_ID: 8xk1p2q3r4s5t
   SQL_TEXT: SELECT * FROM orders WHERE status='pending' AND created_at>...
   EXECUTIONS: 12580  ELAPSED_TIME: 40875600000 (us)  DISK_READS: 2450000

=== 慢 SQL TOP5（V$SQLAREA - 平均耗时，按 ELAPSED_TIME/EXECUTIONS 排序） ===
1. SQL_ID: 8xk1p2q3r4s5t
   SQL_TEXT: SELECT * FROM orders WHERE status='pending' AND created_at>...
   EXECUTIONS: 12580  AVG_ELAPSED: 3250000 (us)  DISK_READS: 2450000

=== V$SQL_PLAN 历史执行计划 ===
ID=1  OPERATION=TABLE ACCESS  OPTIONS=FULL  OBJECT_NAME=ORDERS
      COST=12345  CARDINALITY=1000000  ACCESS_PREDICATES="status"='pending'
提示：走全表扫描，需结合表规模、返回比例、谓词选择性判断是否合理；
     若返回比例较小且谓词选择性较高，可建议为 (status, created_at) 设计复合索引（交由索引设计类 Skill）

=== EXPLAIN 预估执行计划（不实际执行 SQL） ===
（如未提供 AUTOTRACE 报告，本 Skill 仅基于 EXPLAIN 预估计划与 V$SQL_PLAN 历史计划分析；
 如需实际算子耗时 A-Rows / A-Time，请由具备变更权限的运维人员在独立会话中执行
 ALTER SESSION SET statistics_level = typical; SET AUTOTRACE ON; <SQL>;
 然后将报告通过 autotrace_output 参数提供给本 Skill 解读。）

=== AUTOTRACE 报告解读（用户已提供 autotrace_output 时） ===
Operation=TABLE ACCESS FULL  E-Rows=1000000  A-Rows=320
提示：E-Rows 与 A-Rows 偏差较大，说明基数估算存在偏差；
     可能原因含统计信息陈旧 / 数据倾斜 / 谓词相关性等，需进一步确认；
     建议结合统计信息刷新与谓词相关性复核（交由统计刷新类 Skill）

=== 等待事件分析 ===
V$SESSION（实时慢会话）：
  SID=1234  WAIT_EVENT='db file sequential read'  WAIT_CLASS=USER I/O  SQL_ID=8xk1p2q3r4s5t
  EXEC_START_TIME=2026-08-20 10:00:00
V$SESSION_WAIT（当前等待，仅 SID + WAIT_EVENT 两字段）：
  SID=1234  WAIT_EVENT='db file sequential read'
V$SESSION_EVENT（会话累计等待）：
  SID=1234  EVENT='db file sequential read'  WAIT_CLASS=USER I/O  TOTAL_WAITS=4231  TIME_WAITED=1850(ms)
提示：USER I/O 等待较高，可能与全表扫描相关；需结合执行计划与表规模进一步确认根因
```

## 安全边界
- 安全等级为 `query`（只读安全），仅做查询与诊断。
- **不执行任何 DDL / DML、不创建 / 删除索引、不刷新统计信息、不修改数据库参数**。
- **不自动执行 `ALTER SESSION SET statistics_level = ...`**（会修改当前会话状态）。
- **不自动执行 `SET AUTOTRACE ON / TRACEONLY / ...`**（会真正执行 DML 并修改会话状态）。
- **不自动执行用户提供的实际 SQL / DML**（避免任何可能改变数据库状态的行为）。
- **AUTOTRACE 报告仅限解读用户已提供的输出**，不由本 Skill 自动获取。
- 不开启 / 关闭慢日志开关、不清理 `slow.log` 文件或 `SLOW_LOG$` 表数据。
- 不修改 `ENABLE_SLOW_LOG` / `SLOW_LOG_TIME_THRESHOLD` 等慢日志相关参数。
- 不终止会话、不删除数据、不执行自动修复、不调用其他 Skill。
- 全程可追溯、无高危、单次执行耗时 ≤3s。

## 禁用场景
- 不执行 DDL / DML
- 不创建 / 删除索引（交由索引设计类 Skill）
- 不修改 SQL 语句内容
- 不刷新统计信息（交由统计刷新类 Skill）
- 不修改数据库参数（含 `ENABLE_SLOW_LOG`、`SLOW_LOG_TIME_THRESHOLD` 等，交由参数调优 / 慢日志开关类 Skill）
- **不自动执行 `ALTER SESSION SET statistics_level`、`SET AUTOTRACE`、用户提供的实际 DML**
- **不由本 Skill 自动获取 AUTOTRACE 报告**（仅解读用户已提供的输出）
- 不开启 / 关闭慢日志开关
- 不清理 `slow.log` 文件或 `SLOW_LOG$` 表数据
- 不终止会话、不删除数据、不执行自动修复
- 不调用其他 Skill

## 部署模式限制
依据 YashanDB 官方文档（运行监控 - 日志管理 - 慢日志管理）：
- **慢日志（`SLOW_LOG$` 系统表 / `slow.log` 文件）不适用于存算一体分布式集群部署**。
- 遇到不支持慢日志的部署模式时，本 Skill 自动回退到 `V$SQLAREA` 等 SQL 动态性能视图诊断路径，**不假设 `SLOW_LOG$` 一定可用**，并向用户明确说明回退原因。
- 主备环境中：备库将 `SLOW_LOG_OUTPUT` 设置为 `TABLE` 不会真正写入，仅同步主库的 `SLOW_LOG$`；建议备库保持 `SLOW_LOG_OUTPUT = FILE`。

## YashanDB 技术依据
本技能所用视图 / 参数 / 命令均来源于 YashanDB 官方文档（23.4 版本）：

> **版本兼容说明**：YashanDB 23.4 各小版本字段可能存在差异，本 Skill 不假设所有小版本完全一致。其中 `V$SESSION.LAST_CALL_ET` 依据官方 Release Notes 自 **23.4.14** 起在 `V$SESSION` 中提供，低于该版本的实例应回退使用 `EXEC_START_TIME`（TIMESTAMP 类型）进行辅助判断。其他字段（如 `SQL_STATE_TIME` 等）在不同小版本中含义或可见性可能存在差异，使用前应通过 `DESC V$SESSION` 在目标实例确认。

### 慢日志相关参数（来源：数据库管理 - 运行监控 - 日志管理 - 慢日志管理）
- `ENABLE_SLOW_LOG`：慢日志开关，默认 `FALSE`
- `SLOW_LOG_TIME_THRESHOLD`：慢日志时间阈值，单位毫秒，默认 `1000`
- `SLOW_LOG_OUTPUT`：输出方式 `FILE` / `TABLE`，默认 `FILE`
  - `TABLE`：慢日志输出到 `SLOW_LOG$` 系统表
  - `FILE`：慢日志输出到慢日志文件
- `SLOW_LOG_FILE_NAME` / `SLOW_LOG_FILE_PATH`：慢日志文件名 / 路径
- `SLOW_LOG_SQL_MAX_LEN`：SQL 最大长度，单位字节，默认 `2000`；为 `0` 时不限制长度，启用 `SLOW_LOG$.SQL_FULLTEXT`
- `SLOW_LOG_PARAM_MAX_LEN`：单个绑定参数最大长度，单位字节
- 查看参数：`SHOW PARAMETER <name>`（仅查看，不修改）
- 慢日志默认路径：`$YASDB_HOME/log/集群名/node-nodeid/slow/slow.log`
- 慢日志采用异步输出，队列最大长度 256，线程每 200ms 输出 64 条记录
- **慢日志不适用于存算一体分布式集群部署**

### 慢日志系统表 `SLOW_LOG$`（来源：数据库管理 - 日志管理 - 慢日志内容格式）
官方文档明确定义的列：

| 列名 | 说明 |
|------|------|
| DATABASE_NAME | 数据库名称 |
| USER_NAME | 用户名 |
| START_TIME | 日志记录时的时间，非执行开始时间 |
| USER_HOST | 连接IP |
| QUERY_TIME | 执行时间 |
| ROWS_SENT | 查询返回的行数 |
| SQL_ID | SQL的ID值 |
| SQL_TEXT | SQL语句，超过 `SLOW_LOG_SQL_MAX_LEN` 会截断 |
| SQL_FULLTEXT | SQL完整语句，`SLOW_LOG_SQL_MAX_LEN = 0` 时启用 |
| SQL_PARAMS | SQL的所有绑定参数，以逗号分隔，最大容纳 64KB 数据 |

> 本表自带 SQL 文本与绑定参数字段，**优先直接读取 `SLOW_LOG$` 即可取得完整 SQL**；如需补充共享池统计（执行次数 / 累计耗时 / 磁盘读），可基于 `SQL_ID` 关联 `V$SQLAREA`，但 SQL 文本本身应优先取自 `SLOW_LOG$`，避免因 SQL 已老化出共享池而丢失。

### 慢日志文件格式（来源：数据库管理 - 日志管理 - 慢日志内容格式）
慢日志文件字段：`TIME` / `USER_HOST` / `DB_NAME` / `COST_EXECUTE_TIME`（秒）/ `COST_OPTIMIZE_TIME`（秒）/ `ROWS_SENT` / `SQL_ID`，后接 `SQL:` 行。

### SQL 视图（来源：参考手册 - 系统视图 - 动态性能视图）
- `V$SQLAREA`：共享 SQL 区统计信息
  - 字段含 `SQL_TEXT` / `SQL_FULLTEXT` / `SQL_ID` / `PARSE_CALLS` / `FETCHES` / `EXECUTIONS` / `DISK_READS` / `ELAPSED_TIME` 等
  - `ELAPSED_TIME` 单位为微秒
  - **累计耗时排序**用 `ORDER BY ELAPSED_TIME DESC`；**平均耗时排序**用 `ORDER BY ELAPSED_TIME / NULLIF(EXECUTIONS, 0) DESC`，二者不可混淆
- `V$SQL`：子游标级 SQL 统计
- `V$SQLTEXT`：SQL 文本信息
- `V$SQL_BIND_CAPTURE`：绑定变量信息（字段以实际版本为准；若未启用绑定捕获，回退为提示用户参考 `SLOW_LOG$.SQL_PARAMS`）
- `V$SQL_PLAN`：历史执行计划
  - 字段含 `SQL_ID` / `PLAN_HASH_VALUE` / `OPERATION` / `OPTIONS` / `OBJECT_NAME` / `COST` / `CARDINALITY` / `BYTES` / `CPU_COST` / `IO_COST` / `ACCESS_PREDICATES` / `FILTER_PREDICATES` 等

### 会话与等待事件视图（来源：参考手册 - 系统视图 - 动态性能视图）
- `V$SESSION`：当前所有会话信息
  - 字段含 `SID` / `SERIAL#` / `USERNAME` / `STATUS` / `SQL_ID` / `PREV_SQL_ID` / `WAIT_EVENT` / `WAIT_CLASS` / `EXEC_START_TIME` / `PROGRAM` / `OSUSER` / `MACHINE` / `IP_ADDRESS` 等
  - **等待类别 `WAIT_CLASS` 优先从 `V$SESSION` 获取**
  - `LAST_CALL_ET`（会话最近一次调用的执行时间，单位：秒）**依据官方 Release Notes 自 23.4.14 起提供**；低于该版本应回退使用 `EXEC_START_TIME`（TIMESTAMP 类型）进行辅助判断
  - 其他字段（如 `SQL_STATE_TIME` 等）在不同小版本中含义或可见性可能存在差异，使用前应通过 `DESC V$SESSION` 在目标实例确认
- `V$SESSION_WAIT`：会话当前等待事件
  - **依据官方文档：仅含两个字段 `SID` 与 `WAIT_EVENT`**
  - **不存在** `EVENT` / `WAIT_CLASS` / `WAIT_TIME` / `STATE` / `P1` / `P2` / `P3` 等字段
- `V$SESSION_EVENT`：会话累计等待事件统计（`TIME_WAITED` 单位毫秒）
  - 字段含 `SID` / `EVENT` / `WAIT_CLASS` / `TOTAL_WAITS` / `TIME_WAITED` / `AVERAGE_WAIT`
- `V$SYSTEM_EVENT`：系统级等待事件统计
- 分布式集群可使用对应 `DV$` 前缀视图（如 `DV$SESSION` / `DV$SESSION_EVENT`）查看所有节点

### WAIT_CLASS 类别（来源：参考手册 - 等待事件）
- `APPLICATION` / `CONCURRENCY` / `COMMIT` / `USER I/O` / `SYSTEM I/O` / `OTHER` / `IDLE` / `NETWORK` / `CONFIGURATION` / `CLUSTER` / `DISTRIBUTED`

### 执行计划工具（来源：性能调优手册 - 性能调优特性与工具 - AUTOTRACE）
- `EXPLAIN <sql>`：**预估**执行计划，仅由优化器生成，**不实际执行 SQL**，符合本 Skill 只读边界
- `SET AUTOTRACE ON` / `ON EXPLAIN` / `ON STATISTICS` / `TRACEONLY`：**实际执行 SQL** 并展示执行计划 / 统计
  - 前提条件：`STATISTICS_LEVEL` 设置为 `TYPICAL` 或 `ALL`
  - 会话级开启：`ALTER SESSION SET statistics_level = typical`
  - **因会修改会话状态且可能实际执行 DML，本 Skill 不自动执行**
  - 报告字段：`E-Rows` / `A-Rows` / `A-Time` / `Loops` / `Memory` / `Disk`
  - **本 Skill 仅解读用户已通过 `autotrace_output` 参数提供的 AUTOTRACE 报告**

## 异常处理
- **部署模式不支持慢日志**（存算一体分布式集群部署）：直接回退到 `V$SQLAREA` 等共享池视图诊断路径，不假设 `SLOW_LOG$` 一定可用，并向用户明确说明回退原因。
- **慢日志未启用**（`ENABLE_SLOW_LOG = FALSE`）：返回明确提示并自动回退到 `V$SQLAREA` 共享池视图诊断路径，不自动开启慢日志。
- **`SLOW_LOG_OUTPUT = FILE`**：仅提示用户慢日志在文件中，需运维侧通过 `slow.log` 文件查看；本技能在数据库侧回退到共享池视图。
- **`SLOW_LOG$.SQL_FULLTEXT` 不可用**（`SLOW_LOG_SQL_MAX_LEN != 0` 时）：回退到 `SQL_TEXT` 字段（可能被截断），并提示用户调整阈值或查看 `slow.log` 文件。
- **`V$SQL_BIND_CAPTURE` 字段在部分版本未启用或未采集**：仅提示用户参考 `SLOW_LOG$.SQL_PARAMS`，不影响其余诊断维度。
- **AUTOTRACE 报告未提供**：回退到 `EXPLAIN` 预估计划与 `V$SQL_PLAN` 历史计划路径，并提示用户如需实际算子耗时请由具备变更权限的运维人员在独立会话中获取 AUTOTRACE 报告后提供给本 Skill 解读。**本 Skill 不会自动执行 `ALTER SESSION SET statistics_level`、`SET AUTOTRACE` 或用户 DML**。
- **`V$SESSION_WAIT` 字段限制**：仅含 `SID` 与 `WAIT_EVENT`，等待类别从 `V$SESSION.WAIT_CLASS` 获取，累计统计从 `V$SESSION_EVENT` 获取，不杜撰不存在的字段。
- **`V$SESSION.LAST_CALL_ET` 版本差异**：依据 YashanDB 官方 Release Notes，该字段自 23.4.14 起在 `V$SESSION` 中提供；低于该版本的实例应回退使用 `EXEC_START_TIME`（TIMESTAMP 类型）进行辅助判断，并在结果中明确标注时间字段语义。其他字段（如 `SQL_STATE_TIME` 等）在不同小版本中含义或可见性可能存在差异，使用前应通过 `DESC V$SESSION` 在目标实例确认，不假设所有 23.4 小版本字段完全一致。
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。

## 版本记录
- **v1.2.0（2026-08-20）**：准确性修订
  - 清理残留 MySQL 分页语法：将 `LIMIT 100000, 10` 改为 YashanDB 支持的 `OFFSET 100000 ROWS FETCH FIRST 10 ROWS ONLY` 形式
  - 修正 `PARSE_CALLS` 过度推断：将"频繁硬解析"改为"解析频率较高 / 游标复用可能不足"，并补充 `LOADS` / `VERSION_COUNT` / `INVALIDATIONS` 作为硬解析判断的综合依据
  - 避免绝对化结论：`TABLE ACCESS FULL` / `INDEX UNIQUE SCAN` / `E-Rows 与 A-Rows 偏差` 等改为基于证据的表述（"可能 / 需进一步确认"），不将单一指标直接等同于根因
  - 补充版本兼容说明：`V$SESSION.LAST_CALL_ET` 依据官方 Release Notes 自 23.4.14 起提供，低版本回退 `EXEC_START_TIME`；其他字段不假设所有 23.4 小版本完全一致
- **v1.1.0（2026-08-20）**：依据 YashanDB 官方文档修订
  - 修正 `V$SESSION_WAIT`：仅含 `SID` 与 `WAIT_EVENT` 两字段；等待类别从 `V$SESSION.WAIT_CLASS` 获取；累计统计使用 `V$SESSION_EVENT`
  - 修复 `safe_level = query` 与 AUTOTRACE 的安全冲突：移除自动 `ALTER SESSION SET statistics_level` / `SET AUTOTRACE` / 自动执行用户 DML 的步骤；AUTOTRACE 报告仅限解读用户已通过 `autotrace_output` 参数提供的输出
  - 修正 `SLOW_LOG$` 使用方式：直接读取 `SQL_TEXT` / `SQL_FULLTEXT` / `SQL_PARAMS` 字段，`V$SQLAREA` 仅作可选补充关联
  - 修正 TOP N 查询：区分"累计耗时 TOP N"（`ORDER BY ELAPSED_TIME`）与"平均耗时 TOP N"（`ORDER BY ELAPSED_TIME / NULLIF(EXECUTIONS,0)`）
  - 增加部署模式限制：慢日志不适用于存算一体分布式集群部署，遇到时回退到 `V$SQLAREA` 等共享池视图诊断路径
  - 新增入参 `autotrace_output`，用于接收用户已自行获取的 AUTOTRACE 报告文本
- v1.0.0（2026-08-20）：新建。基于 YashanDB 慢日志与共享池视图的只读慢查询诊断，单一职责，不执行任何变更。
