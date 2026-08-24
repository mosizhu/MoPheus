# OceanBase Oracle 租户死锁分析 说明文档

## 能力简介
本技能为只读诊断技能，基于 `SYS.GV$OB_DEADLOCK_EVENT_HISTORY`、`SYS.GV$LOCK_WAIT_STAT`、`SYS.GV$SESSION_WAIT` 等系统视图，对死锁事件进行根因分析与锁等待链推理，并产出预防建议（不执行任何变更）。仅适用于 Oracle 租户模式。

## 适用场景
- 死锁根因分析（发生死锁后回溯原因）
- 高频死锁排查（分析死锁历史趋势与模式）
- 锁等待链分析（当前阻塞会话定位）
- 行锁与事务冲突诊断（锁争用热点识别）
- 死锁预防（事务加锁顺序优化、隔离级别评估）
- 长事务持有锁诊断（事务超时与锁释放问题）

## 触发话术
- "帮我分析 OceanBase Oracle 租户的死锁问题"
- "OceanBase Oracle 租户最近有没有死锁，帮我看看原因"
- "查一下 OceanBase Oracle 租户当前的锁等待情况"
- "OceanBase Oracle 租户有哪些事务在持有锁，哪个等得最久"
- "分析 OceanBase Oracle 租户的死锁历史，看看高频死锁模式"
- "OceanBase Oracle 租户死锁诊断"
- "帮我看看 OceanBase Oracle 租户的锁等待链"
- "OceanBase Oracle 租户长事务占了锁，排查一下"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | OceanBase 实例地址（host:port） |
| time_range_minutes | integer | 否 | 60 | 死锁历史事件分析时间范围（分钟） |
| deadlock_event_id | integer | 否 | 0 | 指定死锁事件 ID 进行深度分析（不填则分析最近死锁事件） |
| transaction_id | string | 否 | | 指定事务 ID 分析其锁等待链（可选） |

## 输出示例

```
=== OceanBase Oracle 租户死锁分析报告 ===
分析时间范围: 2026-08-18 14:00:00 → 2026-08-18 15:00:00

--- 死锁事件确认 ---
近 60 分钟内共发现 3 次死锁事件

最近死锁事件详情:
  事件 ID:      10042
  发生时间:      2026-08-18 14:35:22
  事务 1 ID:    T1001
  事务 2 ID:    T1002
  被回滚事务:    T1001
  锁对象:       table_id=50001, row_key=0x80000001
  锁模式:       EXCLUSIVE

--- 死锁参与事务 SQL 溯源 ---
事务 T1001 执行 SQL:
  UPDATE orders SET status = 'shipped' WHERE order_id = 1001;

事务 T1002 执行 SQL:
  UPDATE orders SET status = 'cancelled' WHERE order_id = 1002;

--- 死锁根因分析 ---
模式: 双向更新死锁
原因: 事务 T1001 更新 order_id=1001 后尝试更新 order_id=1002，
      事务 T1002 更新 order_id=1002 后尝试更新 order_id=1001，
      形成锁持有-等待环，T1001 因改动行数较少被回滚。

--- 锁等待链分析 ---
当前活跃锁等待:
  T2003 (持有锁) → T2004 (等待 12.5s)
  T2005 (持有锁) → T2006 (等待 8.3s) → T2007 (等待 5.1s)

--- 长事务告警 ---
T3001: 持有锁 125 秒，会话 ID 2048，当前执行: UPDATE inventory ...
T3002: 持有锁 89 秒，会话 ID 3072，当前执行: SELECT ... FOR UPDATE

--- 预防建议 ---
1. 统一按 order_id 排序后更新，避免交叉锁顺序
2. 缩短事务范围，将 UPDATE 操作合并为一条语句
3. 考虑降级隔离级别为 READ COMMITTED（业务允许时）
4. 应用层增加死锁重试机制
```

## 安全边界
- 安全等级为 query（只读安全），仅做查询与参考。
- 不执行任何 DDL/DML、不终止事务/会话、不调整锁参数，全程可追溯、无高危。

## 功能限制
- 不终止事务（不执行 ALTER SYSTEM KILL SESSION）
- 不修改隔离级别（不执行 ALTER SESSION SET ISOLATION_LEVEL）
- 不调整锁相关参数（不执行 ALTER SYSTEM SET）
- 不清理锁资源
- 不调用其它 Skill、不自动修复
- 仅适用于 Oracle 租户模式，MySQL 租户请使用 `db-oceanbase-diagnose-deadlock-mysql`

## 版本兼容性
- 支持 OceanBase 4.x Oracle 租户模式
- 视图前缀：`SYS.GV$OB_*`
- 使用 `ROWNUM` 限制分页，`SYSDATE - N/1440` 计算时间范围，`TO_CHAR()` 格式化时间
- 使用 `SYS_CONNECT_BY_PATH` 构建锁等待链依赖图
- 死锁相关视图需 OceanBase 4.x 版本支持
- 3.x 版本视图名称有差异，不在本技能支持范围内

## 版本记录
- v1.0.0（2026-08-18）：初始版本，基于 OceanBase 4.x Oracle 租户的 GV$OB_DEADLOCK_EVENT_HISTORY、GV$LOCK_WAIT_STAT、GV$SESSION_WAIT 等视图进行死锁分析与锁等待诊断。