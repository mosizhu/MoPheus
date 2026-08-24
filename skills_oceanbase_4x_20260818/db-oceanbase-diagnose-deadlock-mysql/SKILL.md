---
name: "db-oceanbase-diagnose-deadlock-mysql"
description: "OceanBase MySQL 租户死锁分析技能。核心能力：死锁历史事件查询（GV$OB_DEADLOCK_EVENT_HISTORY）、当前锁等待分析（GV$LOCK_WAIT_STAT / GV$SESSION_WAIT）、事务锁信息（GV$OB_TRANSACTION_PARTICIPANTS）、死锁发生时的 SQL 文本溯源（GV$OB_SQL_AUDIT）、死锁图推理（事务间锁持有与等待关系）、死锁模式识别与预防建议。适用场景：MySQL 租户下的死锁根因分析、死锁高频排查、锁等待链分析、行锁与事务冲突诊断、并发事务死锁预防。功能限制：本技能仅做查询与参考，不终止事务/会话、不修改隔离级别、不调整锁相关参数、不清理锁资源。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "OceanBase 实例地址（host:port）"
  - name: "time_range_minutes"
    type: "integer"
    required: false
    default: 60
    desc: "死锁历史事件分析时间范围（分钟）"
  - name: "deadlock_event_id"
    type: "integer"
    required: false
    default: 0
    desc: "指定死锁事件 ID 进行深度分析（可选，不填则分析最近死锁事件）"
  - name: "transaction_id"
    type: "string"
    required: false
    default: ""
    desc: "指定事务 ID 分析其锁等待链（可选）"
support_db: oceanbase-4.x-mysql
safe_level: "query"
author: "团队出厂预置"
update_time: "2026-08-18"
---

# OceanBase MySQL 租户死锁分析

本技能为只读诊断技能，基于 `oceanbase.GV$OB_DEADLOCK_EVENT_HISTORY`、`oceanbase.GV$LOCK_WAIT_STAT`、`oceanbase.GV$SESSION_WAIT` 等系统视图，对死锁事件进行根因分析与锁等待链推理，产出预防建议（不执行任何变更）。仅适用于 MySQL 租户模式。

---

## 核心能力
- 死锁历史事件查询：从 `GV$OB_DEADLOCK_EVENT_HISTORY` 获取死锁事件列表与详情
- 当前锁等待分析：通过 `GV$LOCK_WAIT_STAT` 分析实时锁等待链
- 会话等待事件：通过 `GV$SESSION_WAIT` 定位因锁等待阻塞的会话
- 事务锁信息：通过 `GV$OB_TRANSACTION_PARTICIPANTS` 查看事务参与者与锁持有情况
- 死锁图推理：分析事务间锁持有与等待的依赖环，定位回滚事务
- SQL 文本溯源：从 `GV$OB_SQL_AUDIT` 关联死锁发生时的 SQL 文本
- 死锁模式识别：双向更新、间隙锁冲突、唯一键冲突、外键级联等常见死锁模式

## 适用场景
- 死锁根因分析（发生死锁后回溯原因）
- 高频死锁排查（分析死锁历史趋势与模式）
- 锁等待链分析（当前阻塞会话定位）
- 行锁与事务冲突诊断（锁争用热点识别）
- 死锁预防（事务加锁顺序优化、隔离级别评估）
- 长事务持有锁诊断（事务超时与锁释放问题）

## 功能限制 / 安全边界
- 不终止事务（不执行 `KILL` 或 `ALTER SYSTEM KILL SESSION`）
- 不修改隔离级别（不执行 `SET TRANSACTION ISOLATION LEVEL`）
- 不调整锁相关参数（不执行 `ALTER SYSTEM SET`）
- 不清理锁资源
- 不调用其它 Skill、不自动修复、仅按需手动触发
- 仅适用于 MySQL 租户模式，Oracle 租户请使用 `db-oceanbase-diagnose-deadlock-oracle`

---

## 一、推理框架：死锁诊断链

```
用户报告死锁 / 锁等待超时
    |
    v
[1] 死锁事件确认
    | 查询 GV$OB_DEADLOCK_EVENT_HISTORY → 确认死锁事件存在
    | 分析死锁发生时间、涉及事务与回滚对象
    v
[2] 死锁参与事务分析
    | 提取死锁涉及的事务 ID（TRANSACTION_ID1 / TRANSACTION_ID2）
    | 关联 GV$OB_SQL_AUDIT 获取死锁时的 SQL 文本
    | 分析两个事务的加锁对象与等待关系
    v
[3] 锁等待链分析
    | 查询 GV$LOCK_WAIT_STAT → 当前锁等待关系
    | 查询 GV$SESSION_WAIT → 被锁阻塞的会话
    | 构建锁等待依赖图（阻塞者 → 被阻塞者）
    v
[4] 事务锁持有分析
    | 查询 GV$OB_TRANSACTION_PARTICIPANTS → 事务参与者与锁状态
    | 识别长事务持有锁导致积压
    v
[5] 死锁模式识别
    | 双向更新 / 间隙锁冲突 / 唯一键冲突 / 外键级联
    | 判断死锁成因与复现条件
    v
[6] 给出预防建议（参考，不执行）
```

---

## 二、核心诊断视图

| 视图 | 用途 | 说明 |
|------|------|------|
| `oceanbase.GV$OB_DEADLOCK_EVENT_HISTORY` | 死锁事件历史 | 死锁事件 ID、发生时间、涉及事务、回滚事务、锁对象 |
| `oceanbase.GV$LOCK_WAIT_STAT` | 锁等待统计 | 当前锁等待关系（阻塞事务 → 等待事务） |
| `oceanbase.GV$SESSION_WAIT` | 会话等待事件 | 当前会话等待事件，含锁等待详情 |
| `oceanbase.GV$OB_TRANSACTION_PARTICIPANTS` | 事务参与者 | 活跃事务的参与者信息、锁持有状态 |
| `oceanbase.GV$OB_SQL_AUDIT` | SQL 审计记录 | 关联死锁发生时的 SQL 文本与耗时 |
| `oceanbase.GV$OB_PROCESSLIST` | 进程列表 | 当前活跃会话列表 |

---

## 三、死锁历史事件分析

### 3.1 查看死锁事件历史

```sql
SELECT
    EVENT_ID,
    SVR_IP,
    SVR_PORT,
    TENANT_ID,
    TRANSACTION_ID1,
    TRANSACTION_ID2,
    VICTIM_TRANSACTION_ID,
    LOCK_KEY,
    LOCK_MODE,
    LOCK_OWNER,
    LOCK_REQUESTER,
    CREATE_TIME,
    REPORT_TIME
FROM oceanbase.GV$OB_DEADLOCK_EVENT_HISTORY
WHERE REPORT_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
ORDER BY REPORT_TIME DESC
LIMIT 50;
```

### 3.2 查看指定死锁事件详情

```sql
SELECT
    EVENT_ID,
    TRANSACTION_ID1,
    TRANSACTION_ID2,
    VICTIM_TRANSACTION_ID,
    LOCK_KEY,
    LOCK_MODE,
    LOCK_OWNER,
    LOCK_REQUESTER,
    CREATE_TIME,
    REPORT_TIME
FROM oceanbase.GV$OB_DEADLOCK_EVENT_HISTORY
WHERE EVENT_ID = ${deadlock_event_id};
```

### 3.3 死锁事件统计（按表/锁对象）

```sql
SELECT
    LOCK_KEY,
    LOCK_MODE,
    COUNT(*) AS deadlock_count,
    MIN(REPORT_TIME) AS first_time,
    MAX(REPORT_TIME) AS last_time
FROM oceanbase.GV$OB_DEADLOCK_EVENT_HISTORY
WHERE REPORT_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
GROUP BY LOCK_KEY, LOCK_MODE
ORDER BY deadlock_count DESC
LIMIT 20;
```

### 3.4 死锁事件统计（按时间段）

```sql
SELECT
    DATE_FORMAT(REPORT_TIME, '%Y-%m-%d %H:%i') AS time_bucket,
    COUNT(*) AS deadlock_count
FROM oceanbase.GV$OB_DEADLOCK_EVENT_HISTORY
WHERE REPORT_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
GROUP BY DATE_FORMAT(REPORT_TIME, '%Y-%m-%d %H:%i')
ORDER BY time_bucket DESC;
```

---

## 四、当前锁等待分析

### 4.1 锁等待链查询

```sql
SELECT
    w.SVR_IP,
    w.SVR_PORT,
    w.TENANT_ID,
    w.TRANSACTION_ID AS waiting_transaction_id,
    w.BLOCKED_TRANSACTION_ID AS holding_transaction_id,
    w.LOCK_KEY,
    w.LOCK_MODE,
    w.WAIT_TIME_MICRO / 1000000 AS wait_sec,
    w.WAIT_START_TIME
FROM oceanbase.GV$LOCK_WAIT_STAT w
ORDER BY wait_sec DESC
LIMIT 50;
```

### 4.2 锁等待阻塞会话详情

```sql
SELECT
    w.SVR_IP,
    w.TRANSACTION_ID AS waiting_txn,
    w.BLOCKED_TRANSACTION_ID AS holding_txn,
    ROUND(w.WAIT_TIME_MICRO / 1000000, 3) AS wait_sec,
    w.LOCK_KEY,
    w.LOCK_MODE,
    p.ID AS session_id,
    p.USER AS user_name,
    p.DB AS db_name,
    LEFT(p.INFO, 200) AS current_sql,
    p.TIME AS session_active_sec,
    p.STATE AS session_state
FROM oceanbase.GV$LOCK_WAIT_STAT w
LEFT JOIN oceanbase.GV$OB_PROCESSLIST p
    ON w.SVR_IP = p.SVR_IP
    AND w.SVR_PORT = p.SVR_PORT
    AND w.SESSION_ID = p.ID
ORDER BY w.WAIT_TIME_MICRO DESC
LIMIT 50;
```

### 4.3 会话等待事件（锁等待类）

```sql
SELECT
    SVR_IP,
    SVR_PORT,
    SID,
    EVENT,
    WAIT_CLASS,
    WAIT_TIME_MICRO / 1000000 AS wait_sec,
    STATE,
    P1TEXT, P1,
    P2TEXT, P2,
    P3TEXT, P3
FROM oceanbase.GV$SESSION_WAIT
WHERE WAIT_CLASS IN ('Application', 'Concurrency')
  AND WAIT_TIME_MICRO > 0
ORDER BY WAIT_TIME_MICRO DESC
LIMIT 50;
```

### 4.4 锁等待链依赖图构建

```sql
WITH RECURSIVE lock_chain AS (
    -- 根节点：持有锁但不等待的事务
    SELECT
        BLOCKED_TRANSACTION_ID AS txn_id,
        CAST(BLOCKED_TRANSACTION_ID AS CHAR(500)) AS wait_path,
        0 AS level
    FROM oceanbase.GV$LOCK_WAIT_STAT
    WHERE BLOCKED_TRANSACTION_ID NOT IN (
        SELECT TRANSACTION_ID FROM oceanbase.GV$LOCK_WAIT_STAT
    )
    UNION ALL
    SELECT
        w.TRANSACTION_ID,
        CONCAT(lc.wait_path, ' -> ', w.TRANSACTION_ID),
        lc.level + 1
    FROM lock_chain lc
    JOIN oceanbase.GV$LOCK_WAIT_STAT w
        ON lc.txn_id = w.BLOCKED_TRANSACTION_ID
    WHERE lc.level < 10
)
SELECT DISTINCT wait_path, level
FROM lock_chain
ORDER BY level, wait_path;
```

---

## 五、事务锁持有分析

### 5.1 查看活跃事务锁持有状态

```sql
SELECT
    TENANT_ID,
    TRANSACTION_ID,
    SVR_IP,
    SVR_PORT,
    SESSION_ID,
    PARTICIPANT_ROLE,
    STATE,
    ACTION,
    CTX_CREATE_TIME,
    IS_EXITING
FROM oceanbase.GV$OB_TRANSACTION_PARTICIPANTS
WHERE STATE != 'COMMITTED'
ORDER BY CTX_CREATE_TIME
LIMIT 50;
```

### 5.2 长事务分析（持有锁超过阈值）

```sql
SELECT
    p.TENANT_ID,
    p.TRANSACTION_ID,
    p.SESSION_ID,
    p.CTX_CREATE_TIME,
    TIMESTAMPDIFF(SECOND, p.CTX_CREATE_TIME, NOW()) AS txn_duration_sec,
    s.USER,
    s.DB,
    LEFT(s.INFO, 200) AS current_sql,
    s.STATE
FROM oceanbase.GV$OB_TRANSACTION_PARTICIPANTS p
LEFT JOIN oceanbase.GV$OB_PROCESSLIST s
    ON p.SESSION_ID = s.ID
    AND p.SVR_IP = s.SVR_IP
    AND p.SVR_PORT = s.SVR_PORT
WHERE p.STATE != 'COMMITTED'
  AND TIMESTAMPDIFF(SECOND, p.CTX_CREATE_TIME, NOW()) > 30
ORDER BY txn_duration_sec DESC
LIMIT 20;
```

### 5.3 指定事务的锁信息

```sql
SELECT
    TENANT_ID,
    TRANSACTION_ID,
    SVR_IP,
    SVR_PORT,
    SESSION_ID,
    PARTICIPANT_ROLE,
    STATE,
    ACTION,
    CTX_CREATE_TIME,
    IS_EXITING
FROM oceanbase.GV$OB_TRANSACTION_PARTICIPANTS
WHERE TRANSACTION_ID = '${transaction_id}';
```

---

## 六、死锁 SQL 溯源

### 6.1 死锁发生时的 SQL 关联

```sql
SELECT
    SQL_ID,
    LEFT(QUERY_SQL, 500) AS sql_text,
    REQUEST_TIME,
    ROUND(ELAPSED_TIME / 1000000, 3) AS elapsed_sec,
    ROUND(APPLICATION_WAIT_TIME / 1000000, 3) AS app_wait_sec,
    ROUND(CONCURRENCY_WAIT_TIME / 1000000, 3) AS concurrency_wait_sec,
    AFFECTED_ROWS,
    RETURN_ROWS,
    TENANT_NAME,
    DB_NAME,
    USER_NAME
FROM oceanbase.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
  AND IS_INNER_SQL = 0
  AND RET_CODE = -4006
ORDER BY REQUEST_TIME DESC
LIMIT 50;
```

### 6.2 锁等待相关 SQL 分析

```sql
SELECT
    SQL_ID,
    LEFT(QUERY_SQL, 300) AS sql_preview,
    COUNT(*) AS exec_count,
    ROUND(AVG(APPLICATION_WAIT_TIME) / 1000000, 3) AS avg_app_wait_sec,
    ROUND(MAX(APPLICATION_WAIT_TIME) / 1000000, 3) AS max_app_wait_sec,
    ROUND(AVG(CONCURRENCY_WAIT_TIME) / 1000000, 3) AS avg_concurrency_wait_sec,
    ROUND(AVG(ELAPSED_TIME) / 1000000, 3) AS avg_elapsed_sec
FROM oceanbase.GV$OB_SQL_AUDIT
WHERE REQUEST_TIME > DATE_SUB(NOW(), INTERVAL ${time_range_minutes} MINUTE)
  AND IS_INNER_SQL = 0
  AND (APPLICATION_WAIT_TIME > 1000000 OR CONCURRENCY_WAIT_TIME > 1000000)
GROUP BY SQL_ID
ORDER BY avg_app_wait_sec DESC
LIMIT 20;
```

---

## 七、死锁模式识别

### 7.1 常见死锁模式

| 模式 | 成因 | 特征 | 预防 |
|------|------|------|------|
| 双向更新 | 事务 A 更新行 1 等行 2，事务 B 更新行 2 等行 1 | 两个事务分别持有对方需要的行锁 | 统一访问顺序（按主键排序后更新） |
| 间隙锁冲突 | RR 隔离级别下范围查询 + 并发插入 | 间隙锁阻止插入意向锁 | 缩小范围或降级为 READ COMMITTED |
| 唯一键冲突 | 并发插入相同唯一键 | 重复键加锁冲突 | INSERT IGNORE / ON DUPLICATE KEY UPDATE |
| 外键级联 | 父表与子表交叉更新 | 级联更新导致锁顺序不一致 | 先更新父表再更新子表 |
| 索引缺失 | 全表扫描加大量锁 | 更新条件不命中索引导致锁升级 | 补索引降低锁粒度 |
| 分布式死锁 | 跨节点事务锁冲突 | 分布式事务参与者持有锁在多个节点 | 减少跨节点事务、优化表分区 |

### 7.2 死锁模式判断流程

```
1. 从死锁事件中提取两个事务的 SQL 文本
2. 分析 SQL 访问的表和索引：
   - 是否操作同一张表 → 双向更新 / 唯一键冲突
   - 是否涉及范围查询 → 间隙锁冲突
   - 是否涉及外键表 → 外键级联
   - 是否全表扫描 → 索引缺失
3. 检查锁模式（LOCK_MODE）：
   - EXCLUSIVE + EXCLUSIVE → 行锁冲突
   - SHARED + EXCLUSIVE → 读写锁冲突
   - GAP + INSERT_INTENTION → 间隙锁冲突
4. 判断回滚事务（VICTIM_TRANSACTION_ID）→ 回滚改动行数较少的事务
```

---

## 八、隔离级别与锁参数检查

### 8.1 查看当前隔离级别

```sql
SELECT @@tx_isolation AS tx_isolation;
SELECT @@global.tx_isolation AS global_tx_isolation;
```

### 8.2 锁相关参数

```sql
SHOW VARIABLES LIKE '%lock_wait_timeout%';
SHOW VARIABLES LIKE '%innodb_lock_wait_timeout%';
SHOW VARIABLES LIKE '%deadlock_detect%';
SHOW VARIABLES LIKE '%transaction_isolation%';
```

---

## 九、关键诊断阈值

| 指标 | 正常范围 | 需关注 | 严重 |
|------|---------|--------|------|
| 死锁频率 | 0 次/小时 | 1 ~ 5 次/小时 | > 5 次/小时 |
| 锁等待时长 | < 1s | 1s ~ 10s | > 10s |
| 锁等待会话数 | < 5 | 5 ~ 20 | > 20 |
| 事务持有锁时长 | < 10s | 10s ~ 30s | > 30s |
| Application Wait 占比 | < 5% | 5% ~ 15% | > 15% |
| 锁等待链深度 | 1 ~ 2 | 3 ~ 5 | > 5 |

---

## 十、诊断结论与优化建议（参考）

### 10.1 死锁根因诊断

| 特征 | 诊断结论 | 优化方向 |
|------|---------|---------|
| 双向更新死锁 | 事务加锁顺序不一致 | 统一按主键排序更新，缩短事务范围 |
| 间隙锁死锁 | RR 隔离级别间隙锁冲突 | 降低隔离级别至 READ COMMITTED（业务允许时） |
| 唯一键死锁 | 并发插入冲突 | 使用 INSERT IGNORE / ON DUPLICATE KEY UPDATE |
| 外键死锁 | 级联约束锁顺序不一致 | 外键列加索引，统一操作顺序 |
| 大量锁等待 | 索引缺失导致全表锁 | 为 WHERE 条件列补索引 |
| 长事务锁等待 | 事务未及时提交 | 拆分大事务、设置语句超时 |

### 10.2 预防建议

| 建议 | 说明 |
|------|------|
| 统一访问顺序 | 多表操作时按主键 / 索引排序后更新，避免交叉锁 |
| 缩短事务 | 减少事务内操作步骤，尽快提交释放锁 |
| 合理隔离级别 | 非严格要求 RR 的场景可降级为 READ COMMITTED |
| 超时控制 | 设置 `lock_wait_timeout` 避免长时间锁等待 |
| 索引优化 | 确保 WHERE 条件列有索引，避免全表扫描锁升级 |
| 重试机制 | 应用层实现死锁回滚后自动重试 |
| 错峰执行 | 批量操作避开高峰期，降低并发冲突 |

---

## 异常处理
- 单条查询失败不影响整体，标记该维度异常后继续其余查询。
- 实例连接失败返回明确连接错误信息，不输出数据库原始异常堆栈。
- `GV$OB_DEADLOCK_EVENT_HISTORY` 为空时，提示近期无死锁事件，可扩大时间范围或检查是否有锁等待。
- `GV$LOCK_WAIT_STAT` 为空时，提示当前无锁等待。
- 视图不存在时，提示确认版本兼容性（需 OceanBase 4.x MySQL 租户）。
- 本技能仅做只读查询，不执行任何 DDL/DML，单次执行耗时 ≤5s，无第三方依赖、无常驻逻辑。

## 输出格式
- 结构化输出死锁分析报告，包含：
  - 死锁事件确认（事件 ID、时间、涉及事务、回滚事务）
  - 死锁参与事务 SQL 溯源
  - 锁等待链分析（阻塞者 → 被阻塞者依赖图）
  - 事务锁持有状态（长事务告警）
  - 死锁模式识别与根因结论
  - 预防建议（参考，不执行）
- 标注租户模式为 MySQL 租户及分析时间范围