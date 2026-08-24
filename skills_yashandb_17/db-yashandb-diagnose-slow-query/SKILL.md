---
name: "db-yashandb-diagnose-slow-query"
description: "YashanDB 慢查询诊断分析技能。核心能力：在数据库侧直接分析慢日志系统表 SLOW_LOG$（自带 SQL_TEXT / SQL_FULLTEXT / SQL_PARAMS 字段，无需关联 V$SQLAREA 即可取得完整 SQL），并结合 SQL 共享池视图（V$SQLAREA / V$SQL）定位慢 SQL，结合 V$SQL_PLAN 历史执行计划、EXPLAIN 预估执行计划、V$SESSION / V$SESSION_WAIT / V$SESSION_EVENT 等待事件分析慢 SQL 根因，输出诊断结论与优化方向建议。当 SLOW_LOG_OUTPUT=FILE 时，本技能不直接读取 slow.log 文件，仅明确提示慢日志位于 slow.log 由用户/运维从文件侧获取，并在数据库侧回退到 V$SQLAREA 等共享池视图诊断。适用场景：慢 SQL TOP N 筛查、指定 SQL_ID / SQL 文本的执行计划与等待事件深度诊断、全表扫描 / 索引失效 / 统计信息可能陈旧 / 资源争用类慢查询定位。禁用场景：本技能严格只读，不执行 DDL / DML、不创建 / 删除索引、不刷新统计信息、不修改数据库参数、不自动执行 ALTER SESSION / SET AUTOTRACE / 用户提供的实际 DML，不自动获取 AUTOTRACE 报告（仅解读用户已提供的 AUTOTRACE 输出）、不终止会话、不删除数据、不执行自动修复。"
version: "v1.2.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "YashanDB 实例地址（host:port）"
  - name: "sql_text"
    type: "string"
    required: false
    default: ""
    desc: "待诊断的 SQL 语句（可选，用于 EXPLAIN 预估执行计划与谓词分析；本 Skill 不会真正执行该 SQL）"
  - name: "sql_id"
    type: "string"
    required: false
    default: ""
    desc: "待诊断的 SQL_ID（可选，定位共享池 / 慢日志中的具体 SQL）"
  - name: "top_n"
    type: "integer"
    required: false
    default: 20
    desc: "TOP N 慢 SQL 数量，默认 20"
  - name: "autotrace_output"
    type: "string"
    required: false
    default: ""
    desc: "用户已自行获取的 AUTOTRACE 报告文本（可选，本 Skill 仅解读，不自动执行 SQL 获取 AUTOTRACE）"
support_db: yashandb
safe_level: "query"
author: "出厂预置"
update_time: "2026-08-20"
---

# YashanDB 慢查询诊断

本技能为严格只读的诊断分析技能，从慢日志与共享池视图定位慢 SQL，结合历史 / 预估执行计划与等待事件分析慢查询根因，并产出优化方向建议。本技能不执行任何会改变数据库或会话状态的操作。

---

## 核心能力
- 在数据库侧直接分析慢日志系统表 `SLOW_LOG$` 筛查 TOP N 慢 SQL，**直接读取 `SLOW_LOG$` 中的 `SQL_TEXT` / `SQL_FULLTEXT` / `SQL_PARAMS` 字段**，无需关联 `V$SQLAREA` 即可取得完整 SQL；当 `SLOW_LOG_OUTPUT=FILE` 时，不直接读取 `slow.log` 文件，仅提示用户/运维从文件侧获取，并在数据库侧回退到 `V$SQLAREA` 等共享池视图诊断
- 从共享池视图（`V$SQLAREA` / `V$SQL`）按累计耗时 / 平均耗时 / 磁盘读 / 解析次数等维度定位慢 SQL
- 基于 `V$SQL_PLAN` 查询历史执行计划（`COST` / `CARDINALITY` / `ACCESS_PREDICATES` / `FILTER_PREDICATES` 等）
- 通过 `EXPLAIN` 生成预估执行计划（不实际执行 SQL）
- **解读用户已提供的 AUTOTRACE 报告**（不自动执行 `SET AUTOTRACE`、不自动执行 `ALTER SESSION SET statistics_level`、不自动执行用户 DML）
- 关联 `V$SESSION` / `V$SESSION_WAIT` / `V$SESSION_EVENT` 分析执行慢的会话等待事件
- 输出诊断结论与优化方向建议（不执行任何变更）

## 适用场景
- 慢查询日志 TOP N 筛查与统计分析
- 指定 `SQL_ID` / SQL 文本的执行计划与等待事件深度诊断
- 识别全表扫描、索引失效、统计信息可能陈旧
- 资源争用（锁 / IO / 内存）类慢 SQL 根因定位
- 用户已通过其他途径获取 AUTOTRACE 报告，需本 Skill 解读分析

## 禁用场景 / 安全边界
- **严格只读**：仅做查询与诊断，输出建议不执行变更
- 不执行 DDL / DML
- 不创建 / 删除索引
- 不刷新统计信息（不执行 `DBMS_STATS` 包相关过程）
- 不修改数据库参数（含 `ENABLE_SLOW_LOG`、`SLOW_LOG_TIME_THRESHOLD` 等慢日志相关参数）
- **不自动执行 `ALTER SESSION SET statistics_level = ...`**（会修改当前会话状态）
- **不自动执行 `SET AUTOTRACE ON / TRACEONLY / ...`**（会真正执行 DML 并修改会话状态）
- **不自动执行用户提供的实际 SQL / DML**（避免任何可能改变数据库状态的行为）
- **AUTOTRACE 报告仅限解读用户已提供的输出**，不由本 Skill 自动获取
- 不开启 / 关闭慢日志开关、不清理 `slow.log` 文件或 `SLOW_LOG$` 表数据
- 不终止会话、不删除数据、不执行自动修复
- 不调用其它 Skill、仅按需手动触发，单次执行耗时 ≤3s

---

## 一、推理框架：慢查询诊断链

```
用户报告查询慢 / 业务侧响应抖动
    |
    v
[1] 检查部署模式与慢日志可用性
    | 慢日志不适用于存算一体分布式集群部署 → 回退到 V$ 视图诊断路径
    | 单机 / 共享集群 / 分布式集群部署 → 继续
    v
[2] 定位慢 SQL 来源
    | 慢日志（SLOW_LOG$ / slow.log）  ← 阈值已生效且输出方式已配置
    |   - SLOW_LOG$ 自带 SQL_TEXT / SQL_FULLTEXT / SQL_PARAMS，无需关联共享池
    | 或共享池视图 V$SQLAREA 按 ELAPSED_TIME / DISK_READS / EXECUTIONS 排序
    v
[3] 取执行计划（只读，不执行用户 SQL）
    | V$SQL_PLAN 历史计划（已存在的执行计划，不重新执行）
    | EXPLAIN <SQL>   ← 仅生成预估计划，不实际执行 SQL
    | 用户提供 AUTOTRACE 报告 → 本 Skill 仅解读，不自动获取
    v
[4] 判断根因（基于证据，避免绝对化结论）
    | 全表扫描（TABLE ACCESS FULL）→ 结合表规模、返回比例、谓词选择性判断是否合理
    | 索引未选（有索引但走全表）→ 可能存在隐式转换 / 列上函数 / 统计过期，需进一步确认
    | 估算行数与实际行数偏差大 → 可能基数估算偏差，可能原因含统计信息陈旧 / 数据倾斜 / 谓词相关性等（仅当用户提供 AUTOTRACE 时可见 A-Rows）
    | 大量排序 / 临时表 → ORDER BY / GROUP BY 可能未命中索引，需结合 Disk 字段确认
    v
[5] 关联等待事件与资源（只读）
    | V$SESSION.WAIT_EVENT / WAIT_CLASS → 实时慢会话定位与等待类别
    | V$SESSION_WAIT.WAIT_EVENT → 当前等待事件（仅 SID + WAIT_EVENT 两字段）
    | V$SESSION_EVENT → 累计等待统计（TOTAL_WAITS / TIME_WAITED / AVERAGE_WAIT）
    v
[6] 输出诊断结论与优化方向（参考，不执行）
    | 索引建议 → 交由索引设计类 Skill
    | 统计刷新 → 交由统计信息类 Skill
    | SQL 改写 → 交由 SQL 改写类 Skill
    | 参数 / 资源调优 → 交由参数调优类 Skill
```

---

## 二、慢日志配置查看（只读，不修改）

仅查看慢日志相关参数，不执行 `ALTER SYSTEM SET`。

```sql
-- 查看慢日志是否开启
SHOW PARAMETER ENABLE_SLOW_LOG;

-- 查看慢日志时间阈值（单位：毫秒）
SHOW PARAMETER SLOW_LOG_TIME_THRESHOLD;

-- 查看慢日志输出方式（FILE / TABLE）
SHOW PARAMETER SLOW_LOG_OUTPUT;

-- 查看慢日志文件名与路径
SHOW PARAMETER SLOW_LOG_FILE_NAME;
SHOW PARAMETER SLOW_LOG_FILE_PATH;

-- 查看慢日志 SQL 最大长度
SHOW PARAMETER SLOW_LOG_SQL_MAX_LEN;
```

> **保守处理**：
> - 若部署模式为存算一体分布式集群，慢日志不可用，本技能直接回退到 `V$SQLAREA` 等共享池视图诊断路径。
> - 若 `ENABLE_SLOW_LOG = FALSE` 或 `SLOW_LOG_OUTPUT` 未配置为期望方式，本技能仅提示用户"慢日志未启用 / 未输出到表"并回退到共享池视图诊断路径，不自动开启慢日志。

---

## 三、慢 SQL 定位（只读）

### 3.1 从慢日志表 `SLOW_LOG$` 筛查（仅 `SLOW_LOG_OUTPUT = TABLE` 时可用）

`SLOW_LOG$` 表自带 SQL 文本与绑定参数字段，**优先直接读取**，无需关联 `V$SQLAREA`。

```sql
-- SLOW_LOG$ 实际字段（来源：YashanDB 官方文档 - 日志管理 - 慢日志内容格式）：
--   DATABASE_NAME  数据库名称
--   USER_NAME      用户名
--   START_TIME     日志记录时的时间，非执行开始时间
--   USER_HOST      连接IP
--   QUERY_TIME     执行时间
--   ROWS_SENT      查询返回的行数
--   SQL_ID         SQL的ID值
--   SQL_TEXT       SQL语句，超过 SLOW_LOG_SQL_MAX_LEN 会截断
--   SQL_FULLTEXT   SQL完整语句（SLOW_LOG_SQL_MAX_LEN = 0 时启用）
--   SQL_PARAMS     SQL的所有绑定参数，以逗号分隔，最大容纳64KB

-- TOP N 慢 SQL：直接从 SLOW_LOG$ 读取 SQL 文本与绑定参数
SELECT SQL_ID,
       USER_NAME,
       DATABASE_NAME,
       START_TIME,
       QUERY_TIME,
       ROWS_SENT,
       SQL_FULLTEXT,
       SQL_PARAMS
FROM   SLOW_LOG$
ORDER BY QUERY_TIME DESC
FETCH FIRST :top_n ROWS ONLY;

-- 如 SQL_FULLTEXT 不可用（SLOW_LOG_SQL_MAX_LEN != 0），回退使用 SQL_TEXT
SELECT SQL_ID,
       USER_NAME,
       START_TIME,
       QUERY_TIME,
       ROWS_SENT,
       SQL_TEXT,
       SQL_PARAMS
FROM   SLOW_LOG$
ORDER BY QUERY_TIME DESC
FETCH FIRST :top_n ROWS ONLY;
```

> **可选补充关联**：如需补充共享池统计（执行次数 / 累计耗时 / 磁盘读），可基于 `SQL_ID` 关联 `V$SQLAREA`；但 SQL 文本本身应优先取自 `SLOW_LOG$`，避免因 SQL 已老化出共享池而丢失。

### 3.2 从共享池视图 `V$SQLAREA` 定位（部署模式不支持慢日志或慢日志未开启时使用）

```sql
-- 累计耗时 TOP N（按 ELAPSED_TIME 总耗时，单位：微秒）
SELECT SQL_ID,
       SQL_TEXT,
       EXECUTIONS,
       ELAPSED_TIME,
       DISK_READS,
       FETCHES,
       PARSE_CALLS
FROM   V$SQLAREA
WHERE  EXECUTIONS > 0
ORDER BY ELAPSED_TIME DESC
FETCH FIRST :top_n ROWS ONLY;

-- 平均耗时 TOP N（按 ELAPSED_TIME / EXECUTIONS 排序，注意与"累计耗时"区分）
SELECT SQL_ID,
       SQL_TEXT,
       EXECUTIONS,
       ELAPSED_TIME,
       ROUND(ELAPSED_TIME / NULLIF(EXECUTIONS, 0), 2) AS AVG_ELAPSED_US,
       DISK_READS,
       FETCHES,
       PARSE_CALLS
FROM   V$SQLAREA
WHERE  EXECUTIONS > 0
ORDER BY ELAPSED_TIME / NULLIF(EXECUTIONS, 0) DESC
FETCH FIRST :top_n ROWS ONLY;
```

### 3.3 按磁盘读 / 解析次数定位

```sql
-- 高磁盘读 SQL（I/O 密集型）
SELECT SQL_ID, SQL_TEXT, DISK_READS, EXECUTIONS, ELAPSED_TIME
FROM   V$SQLAREA
ORDER BY DISK_READS DESC
FETCH FIRST :top_n ROWS ONLY;

-- 高解析次数 SQL（解析频率较高 / 游标复用可能不足，需进一步结合 LOADS / VERSION_COUNT / INVALIDATIONS 判断是否硬解析）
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

### 3.4 按 `SQL_ID` 精确定位

```sql
-- 获取指定 SQL_ID 的完整文本与统计
SELECT SQL_ID,
       SQL_FULLTEXT,
       EXECUTIONS,
       ELAPSED_TIME,
       DISK_READS,
       FETCHES,
       PARSE_CALLS
FROM   V$SQLAREA
WHERE  SQL_ID = :sql_id;

-- 绑定变量（若开启绑定捕获）
SELECT SQL_ID, NAME, POSITION, VALUE_STRING, LAST_CAPTURED
FROM   V$SQL_BIND_CAPTURE
WHERE  SQL_ID = :sql_id;
```

> **注**：`V$SQL_BIND_CAPTURE` 字段以实际版本为准；若未启用绑定捕获，回退为仅提示用户参考 `SLOW_LOG$.SQL_PARAMS`。

---

## 四、执行计划分析（只读）

### 4.1 历史执行计划（`V$SQL_PLAN`，已存在的执行计划，不重新执行 SQL）

```sql
-- 查询指定 SQL 的历史执行计划
SELECT ID,
       OPERATION,
       OPTIONS,
       OBJECT_NAME,
       COST,
       CARDINALITY,
       BYTES,
       CPU_COST,
       IO_COST,
       ACCESS_PREDICATES,
       FILTER_PREDICATES
FROM   V$SQL_PLAN
WHERE  SQL_ID = :sql_id
ORDER BY ID;
```

### 4.2 预估执行计划（`EXPLAIN`，仅生成预估计划，不实际执行 SQL）

```sql
EXPLAIN <待分析的 SQL>;
```

> `EXPLAIN` 仅由优化器生成预估执行计划，不实际执行 SQL，不修改数据库或会话状态，符合本 Skill 的只读边界。

### 4.3 AUTOTRACE 报告解读（仅解读用户已提供的输出，不自动执行）

**重要安全约束**：
- YashanDB `AUTOTRACE` 会**真正执行待分析的 DML 语句**并展示执行结果与统计信息；
- `ALTER SESSION SET statistics_level = typical|all` 与 `SET AUTOTRACE ON / TRACEONLY` 均会**修改当前会话状态**；
- 本 Skill `safe_level = query`，**禁止自动执行** `ALTER SESSION`、`SET AUTOTRACE` 或用户提供的实际 DML。

因此本 Skill 对 AUTOTRACE 的处理方式为：
1. **接收用户已自行获取的 AUTOTRACE 报告文本**（通过 `autotrace_output` 参数传入）；
2. **仅做解读分析**，不自动执行任何 SQL / 会话参数变更 / AUTOTRACE 开关操作；
3. 若用户未提供 AUTOTRACE 输出，回退到 `EXPLAIN` 预估计划与 `V$SQL_PLAN` 历史计划路径，并提示用户："如需实际算子耗时（A-Rows / A-Time），请由具备变更权限的运维人员在独立会话中执行 `ALTER SESSION SET statistics_level = typical; SET AUTOTRACE ON; <SQL>;` 后将报告提供给本 Skill 解读"。

AUTOTRACE 报告重点字段（解读参考）：

| 字段 | 含义 | 解读提示 |
|------|------|---------|
| Operation | 算子名称 | `TABLE ACCESS FULL` 表示全表扫描，需结合表规模、返回比例、谓词选择性综合判断是否合理；`INDEX RANGE SCAN` 走索引范围扫描 |
| E-Rows | 优化器预估行数 | 与 A-Rows 偏差较大时，说明基数估算存在偏差，可能原因包括统计信息陈旧 / 数据倾斜 / 谓词相关性等，需进一步确认 |
| A-Rows | 实际行数 | 与 E-Rows 偏差较大时，说明基数估算存在偏差，可能原因包括统计信息陈旧 / 数据倾斜 / 谓词相关性等，需进一步确认 |
| A-Time | 算子实际耗时（微秒） | 占比高的算子可能为瓶颈，需结合行数与算子语义判断 |
| Loops | 算子调用次数 | 过高时可能提示嵌套循环驱动行数过多，需进一步确认 |
| Memory | 内存占用 | 排序 / 哈希算子内存占用过高需关注 |
| Disk | 磁盘占用 | 大量磁盘落盘可能提示 VM / 临时空间不足 |

```
算子识别要点（仅供参考，不能脱离查询场景直接定论）：
- TABLE ACCESS FULL        → 全表扫描，需结合表规模、返回比例、谓词选择性判断是否合理
- INDEX RANGE SCAN         → 索引范围扫描，一般用于非唯一索引等值 / 范围访问
- INDEX UNIQUE SCAN        → 适用于唯一索引等值访问，不能脱离查询场景称为"绝对最优"
- HASH JOIN                → 大表等值 JOIN 常用，需关注是否构建合适的哈希表
- NESTED LOOPS             → 小表驱动大表常用，需关注驱动行数与被驱动表访问方式
- SORT ORDER BY            → 排序算子，需关注是否落盘（Disk）
- HASH GROUP BY            → 聚合算子，需关注内存是否足够
```

---

## 五、等待事件与资源分析（只读）

### 5.1 实时慢会话定位（`V$SESSION`，等待类别优先从本视图获取）

`V$SESSION` 自带 `WAIT_EVENT` 与 `WAIT_CLASS` 字段，无需关联 `V$SESSION_WAIT` 即可取得等待类别。

> **版本兼容说明**：
> - `V$SESSION.LAST_CALL_ET`（会话最近一次调用的执行时间，单位：秒）依据 YashanDB 官方 Release Notes，自 **23.4.14** 小版本起在 `V$SESSION` 中提供；更早的小版本可能不存在该字段。
> - 若当前实例版本低于 23.4.14 或字段不存在，应**保守回退**为基于 `EXEC_START_TIME`（当前 SQL 语句开始执行的时间，TIMESTAMP 类型）进行辅助判断：在结果集中直接展示 `EXEC_START_TIME`，由诊断结果结合当前时间进行判断，不使用未经确认的计算语法。
> - `EXEC_START_TIME` 与 `WAIT_EVENT` / `WAIT_CLASS` 在 23.4 各小版本中均可使用，作为通用回退字段。
> - 其他字段（如 `SQL_STATE_TIME` 等）在不同小版本中含义或可见性可能存在差异，使用前应通过 `DESC V$SESSION` 在目标实例确认。

```sql
-- 当前 ACTIVE 会话及其正在执行的 SQL
-- 若实例版本 >= 23.4.14，可使用 LAST_CALL_ET 排序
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
ORDER BY LAST_CALL_ET DESC;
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

### 5.2 当前会话等待事件（`V$SESSION_WAIT`）

> **依据 YashanDB 官方文档**：`V$SESSION_WAIT` 视图**仅包含两个字段**：`SID` 与 `WAIT_EVENT`。
> 不存在 `EVENT` / `WAIT_CLASS` / `WAIT_TIME` / `STATE` / `P1` / `P2` / `P3` 等字段。
> 等待类别请从 `V$SESSION.WAIT_CLASS` 获取，累计等待统计请使用 `V$SESSION_EVENT`。

```sql
-- V$SESSION_WAIT 实际字段（仅 SID + WAIT_EVENT）
-- 用途：查看当前正在等待的会话及其等待事件名称
-- 注：为保持跨版本兼容，统一使用 SE.EXEC_START_TIME 排序（LAST_CALL_ET 仅 23.4.14+ 提供，已在 5.1 中按版本分别处理）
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

### 5.3 会话级等待事件累计（`V$SESSION_EVENT`）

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

### 5.4 等待事件类别速查（YashanDB WAIT_CLASS）

| WAIT_CLASS | 含义 | 慢查询可能相关根因（参考，需结合场景确认） |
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

> **注**：分布式集群部署可使用对应的 `DV$` 前缀视图（如 `DV$SESSION` / `DV$SESSION_EVENT`）查看所有节点信息，字段含义与 `V$` 视图一致。慢日志在主备环境中：备库将 `SLOW_LOG_OUTPUT` 设置为 `TABLE` 不会真正写入，仅同步主库的 `SLOW_LOG$`。

---

## 六、诊断结论与优化建议（参考，不执行）

| 诊断结论 | 关键证据 | 优化方向（交由其他专项 Skill 执行） |
|---------|---------|----------------------------------|
| 全表扫描（需结合表规模与返回比例判断是否合理） | `TABLE ACCESS FULL` + DISK_READS 高 + 返回比例较大 | 索引设计（索引设计类 Skill） |
| 索引失效（隐式转换 / 列上函数 / 前导通配符） | 有索引但走全表，谓词条件异常 | SQL 改写（SQL 改写类 Skill） |
| 统计信息可能陈旧 / 基数估算偏差 | E-Rows 与 A-Rows 偏差较大（需用户提供 AUTOTRACE 报告）；可能原因含统计信息陈旧 / 数据倾斜 / 谓词相关性等 | 统计信息刷新 + 谓词相关性复核（统计刷新类 Skill） |
| 排序 / 临时表落盘 | SORT 算子 Disk 不为 0（需用户提供 AUTOTRACE 报告） | 索引扩展 / VM 参数调优（参数调优类 Skill） |
| 资源争用 | CONCURRENCY / APPLICATION 类等待 | 锁争用诊断 / 并发优化（专项 Skill） |
| I/O 瓶颈 | USER I/O 等待高 + DISK_READS 高 | 数据缓存 / IO 调优（参数调优类 Skill） |
| 网络传输慢 | NETWORK 等待高 + 大结果集 | 减少返回行数（SQL 改写类 Skill） |
| 解析频率较高 / 游标复用可能不足 | `PARSE_CALLS` 接近 `EXECUTIONS`，且 `LOADS` / `VERSION_COUNT` / `INVALIDATIONS` 偏高 | 共享池 / 游标复用调优（参数调优类 Skill） |

## 七、查询优化最佳实践（参考，不执行）

| 问题 | 原因 | 改写 / 调整方向（建议） |
|------|------|----------------------|
| 隐式类型转换 | WHERE 中字符串与数字比较 | 确保类型一致 |
| 前导通配符 | `LIKE '%xxx'` 无法走索引 | 改写为反向存储或全文检索 |
| 函数作用于列 | `WHERE YEAR(col) = 2024` | 改为范围查询 `col >= '2024-01-01' AND col < '2025-01-01'` |
| OR 条件 | OR 导致索引可能失效 | 评估 UNION ALL 改写 |
| 大偏移分页 | `OFFSET 100000 ROWS FETCH FIRST 10 ROWS ONLY`（深翻页性能下降） | keyset 游标分页（基于上一页最大主键） |
| NOT IN 大数据集 | NOT IN 性能差 | 评估 NOT EXISTS / LEFT JOIN |
| 笛卡尔积 | JOIN 缺失连接条件 | 补充连接条件 |

---

## 异常处理
- **部署模式不支持慢日志**（存算一体分布式集群部署）：直接回退到 `V$SQLAREA` 等共享池视图诊断路径，不假设 `SLOW_LOG$` 一定可用，并向用户明确说明回退原因。
- **慢日志未启用**（`ENABLE_SLOW_LOG = FALSE`）：返回明确提示并自动回退到 `V$SQLAREA` 共享池视图诊断路径，不自动开启慢日志。
- **`SLOW_LOG_OUTPUT = FILE`**：仅提示用户慢日志在文件中，需运维侧通过 `slow.log` 文件查看；本技能在数据库侧回退到共享池视图。
- **`SLOW_LOG$.SQL_FULLTEXT` 不可用**（`SLOW_LOG_SQL_MAX_LEN != 0` 时）：回退到 `SQL_TEXT` 字段（可能被截断），并提示用户调整阈值或查看 `slow.log` 文件。
- **`V$SQL_BIND_CAPTURE` 字段在部分版本未启用或未采集**：仅提示用户参考 `SLOW_LOG$.SQL_PARAMS`，不影响其余诊断维度。
- **AUTOTRACE 报告未提供**：回退到 `EXPLAIN` 预估计划与 `V$SQL_PLAN` 历史计划路径，并提示用户如需实际算子耗时（A-Rows / A-Time）请由具备变更权限的运维人员在独立会话中获取 AUTOTRACE 报告后提供给本 Skill 解读。**本 Skill 不会自动执行 `ALTER SESSION SET statistics_level`、`SET AUTOTRACE` 或用户 DML**。
- **`V$SESSION_WAIT` 字段限制**：仅含 `SID` 与 `WAIT_EVENT`，等待类别从 `V$SESSION.WAIT_CLASS` 获取，累计统计从 `V$SESSION_EVENT` 获取，不杜撰不存在的字段。
- **`V$SESSION.LAST_CALL_ET` 版本差异**：依据 YashanDB 官方 Release Notes，该字段自 23.4.14 起在 `V$SESSION` 中提供；低于该版本的实例应回退使用 `EXEC_START_TIME`（TIMESTAMP 类型）进行辅助判断，并在结果中明确标注时间字段语义。其他字段（如 `SQL_STATE_TIME` 等）在不同小版本中含义或可见性可能存在差异，使用前应通过 `DESC V$SESSION` 在目标实例确认，不假设所有 23.4 小版本字段完全一致。
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- 本技能仅做只读查询与诊断，单次执行耗时 ≤3s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出：部署模式与慢日志配置现状（仅查看）、慢 SQL TOP N 列表（区分累计耗时 / 平均耗时 / 磁盘读 / 解析次数多维度）、指定 SQL 的执行计划要点（来自 `V$SQL_PLAN` 历史计划或 `EXPLAIN` 预估计划；如用户提供 AUTOTRACE 报告则补充实际算子耗时解读）、等待事件分析（来自 `V$SESSION` / `V$SESSION_WAIT` / `V$SESSION_EVENT`）、瓶颈定位结论、优化方向建议（指向其他专项 Skill），全程不执行任何变更操作。
