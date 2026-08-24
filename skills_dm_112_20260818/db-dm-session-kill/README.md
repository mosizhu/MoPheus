# db-dm-session-kill

## 能力简介
达梦异常会话应急终止技能。核心能力：根据 SESS_ID 定位阻塞/长事务/异常会话，经二次确认后使用 SP_CLOSE_SESSION 或 ALTER SYSTEM KILL SESSION 终止，全程记录被终止会话信息以便应用重连与审计。适用场景：阻塞链路止血、长事务/空闲事务清理、连接风暴时释放资源、应用僵死会话回收。禁用场景：严禁终止 SYS / SYSDBA 系统会话、严禁终止当前执行会话自身、严禁终止守护/监视线程会话、不修改任何配置参数、不批量循环终止。

## 适用场景
阻塞链路止血（持锁会话导致大面积等待）、长事务/空闲事务清理、连接风暴时快速释放资源、应用僵死会话回收。

## 触发话术
- 「把 SESS_ID=123456 这个阻塞会话杀掉，先做安全和二次确认」
- 「连接风暴了，终止 <host:port> 上几个僵死会话释放资源」
- 「db-dm-session-kill：应急终止达梦异常/阻塞会话」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦实例地址（host:port） |
| instance_port | integer | 否 | 5236 | 达梦实例端口 |

## 输出示例
```json
{
  "skill": "db-dm-session-kill",
  "instance": "192.168.1.10:5236",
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

## 安全边界
修改安全（modify）：仅接受单个明确 SESS_ID，逐个确认、逐个终止，禁止批量/循环扫描终止；硬性拦截 SYS、SYSDBA、守护/监视线程与自身会话；必须二次确认 + 全程记录方可执行；终止仅断开会话连接，不删除数据、不改表结构、不改配置。

## 禁用场景
严禁终止 SYS / SYSDBA 系统会话、严禁终止当前执行会话自身、严禁终止守护/监视线程会话、不修改任何配置参数、不批量循环终止。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
