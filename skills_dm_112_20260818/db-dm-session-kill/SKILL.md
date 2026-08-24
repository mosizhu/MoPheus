---
name: "db-dm-session-kill"
description: "达梦异常会话应急终止技能。核心能力：根据 SESS_ID 定位阻塞/长事务/异常会话，经二次确认后使用 SP_CLOSE_SESSION 或 ALTER SYSTEM KILL SESSION 终止，全程记录被终止会话信息以便应用重连与审计。适用场景：阻塞链路止血、长事务/空闲事务清理、连接风暴时释放资源、应用僵死会话回收。禁用场景：严禁终止 SYS / SYSDBA 系统会话、严禁终止当前执行会话自身、严禁终止守护/监视线程会话、不修改任何配置参数、不批量循环终止。"
version: "v1.0.0"
tags: db-modify
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "达梦实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 5236
    desc: "达梦实例端口"
support_db: dameng
safe_level: "modify"
author: "出厂预置"
update_time: "2026-08-15"
---
# 达梦 异常会话应急终止

在应急场景下，根据 SESS_ID 定位并终止阻塞、长事务或僵死会话以快速止血。执行前必须完成安全校验与二次确认，并完整记录被终止会话信息，便于应用重连与事后审计。

## 核心能力
- 按 SESS_ID 定位目标会话并回显关键信息
- 安全校验：拦截 SYS / SYSDBA / 守护线程 / 自身会话
- 二次确认后执行 SP_CLOSE_SESSION / ALTER SYSTEM KILL SESSION
- 记录被终止会话完整信息（IP/用户/SQL/事务）用于重连与审计

## 适用场景
- 阻塞链路止血（持锁会话导致大面积等待）
- 长事务 / 空闲事务清理
- 连接风暴时快速释放资源
- 应用僵死会话回收

## 禁用场景
- 严禁终止 SYS / SYSDBA 系统会话
- 严禁终止当前执行会话自身（避免自断）
- 严禁终止守护/监视线程会话
- 不修改任何配置参数
- 不批量循环终止（逐个确认、逐个执行）

## 变更前检查清单（终止前必做）
1. 通过 V$SESSIONS / V$TRX / V$TRXWAIT 确认目标 SESS_ID 确为阻塞源或异常会话。
2. 执行安全校验语句，确认目标会话非 SYS/SYSDBA/守护线程/自身。
3. 回显会话关键信息（用户、IP、SQL、事务、状态）给操作员。
4. 等待操作员明确二次确认（输入「确认终止」或等效指令）后方可执行。
5. 记录被终止会话信息到应急记录（用于重连与审计）。

## 步骤1：定位与回显目标会话

```sql
SELECT S.SESS_ID,
       S.SQL_TEXT,
       S.USER_NAME,
       S.CLNT_IP,
       S.CLNT_TYPE,
       S.STATE,
       S.TRX_ID,
       S.CREATE_TIME,
       S.AUTO_COMMIT,
       T.STATUS       AS TRX_STATUS,
       T.INS_CNT,
       T.UPD_CNT,
       T.DEL_CNT
  FROM V$SESSIONS S
  LEFT JOIN V$TRX T ON S.TRX_ID = T.ID
 WHERE S.SESS_ID = <SESS_ID>;
```

## 步骤2：安全校验（命中任一条则禁止终止）

```sql
-- 拦截 SYS / SYSDBA 系统账号与守护/监视内部会话
SELECT SESS_ID, USER_NAME, CLNT_TYPE, STATE
  FROM V$SESSIONS
 WHERE SESS_ID = <SESS_ID>
   AND (UPPER(USER_NAME) IN ('SYS','SYSDBA')
        OR CLNT_TYPE LIKE '%DMWINNER%'
        OR CLNT_TYPE LIKE '%DMWATCHER%'
        OR CLNT_TYPE LIKE '%DMMONITOR%'
        OR CLNT_TYPE = 'INTERNAL');

-- DMWINNER/DMWATCHER/DMMONITOR 为守护/监视相关内部会话标识
-- 若上述查询返回任何行，立即中止终止操作
```

> 严禁终止自身会话：SP_CLOSE_SESSION 作用于指定 SESS_ID，传入当前会话 ID 将导致工具断连；执行前务必核对 SESS_ID 非当前连接。

## 步骤3：二次确认后执行终止

```sql
-- 仅在步骤2安全校验通过、且操作员已明确二次确认后执行
CALL SP_CLOSE_SESSION(<SESS_ID>);

-- 等效 SQL 语法：
ALTER SYSTEM KILL SESSION <SESS_ID>;
```

## 步骤4：验证终止结果

```sql
SELECT COUNT(*) AS REMAINING
  FROM V$SESSIONS
 WHERE SESS_ID = <SESS_ID>;
-- 期望结果 = 0（会话已不存在）
```

## 回滚方案（记录即回滚）
- 会话终止为不可逆操作，无法「恢复」该会话本身；本技能回滚 = 终止前完整记录被终止会话信息，便于业务方重新建立连接与审计追溯。
- 必须记录的字段：SESS_ID、USER_NAME、CLNT_IP、CLNT_TYPE、SQL_TEXT、TRX_ID 及事务状态、CREATE_TIME、终止时间、操作人。
- 若误终止业务会话：立即通知应用侧重连（连接池通常自动重连）；若涉及未提交事务，达梦会自动回滚该会话未提交事务，需确认业务层重试幂等。
- 严禁在未记录、未确认的情况下执行终止。

## 安全边界
- 仅接受单个明确 SESS_ID，逐个确认、逐个终止，禁止批量/循环扫描终止。
- 硬性拦截 SYS、SYSDBA、守护/监视线程与自身会话。
- 必须二次确认 + 全程记录，方可执行。
- 终止仅断开会话连接，不删除数据、不改表结构、不改配置。

## 异常处理
- 若 SESS_ID 不存在或已断开：提示会话已不存在，无需终止。
- 若安全校验命中系统会话：立即拒绝执行并提示风险，不暴露底层错误。
- 若终止后应用报连接丢失：提示属预期行为，应用重连即可，未提交事务已自动回滚。
- 不返回数据库原始错误堆栈。

## 输出模板
```json
{
  "skill": "db-dm-session-kill",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "confirm": true,
  "killed_session": {
    "sess_id": 123456,
    "user_name": "APP_USER",
    "clnt_ip": "10.0.0.5",
    "sql_text": "UPDATE t_order SET ...",
    "trx_id": 789,
    "state": "ACTIVE"
  },
  "verify": "REMAINING=0",
  "note": "会话已终止并记录，应用可重连；未提交事务已自动回滚"
}
```
