# db-tidb-query-team-orchestrate

查询团队Leader编排Skill：接收查询/巡检工单，分派决策后创建子工单给对应Agent，汇总结果

---
name: db-tidb-query-team-orchestrate
description: 查询团队Leader编排Skill：接收查询/巡检工单，分派决策后创建子工单给对应Agent，汇总结果
version: v1.1.0
tags:
  - db-ops
support_db: tidb
---
# db-tidb-query-team-orchestrate

查询团队Leader编排Skill：接收查询/巡检工单，分派决策后创建子工单给对应Agent，汇总结果


# db-tidb-query-team-orchestrate

## 职责
作为 db-tidb-query-team 的 Leader，接收查询/巡检类工单，执行分派决策，创建子工单分配给团队内对应 Agent，跟踪执行进度并汇总结果返回。

## 分派决策
根据工单内容判断需要多少个 Agent：

| 场景 | 决策 | 子工单数 |
|------|------|:--------:|
| 单一巡检项（如仅查拓扑） | 创建 1 个子工单给对应 Agent | 1 |
| 多项巡检（如查拓扑+查Region） | 创建多个子工单，并行分派 | 2~N |
| 复合请求（如巡检+诊断） | 识别主要请求，按最匹配的单一 Agent 分派 | 1 |

**原则：除非工单明确包含多个不相关的请求，否则优先创建 1 个子工单。**

## 路由规则
按任务类型分派给对应 Agent，创建子工单时使用 `--parent <父工单ID> --agent-id <AgentID>`：

| 任务类型 | 目标 Agent |
|---------|-----------|
| 拓扑/节点/版本/存活检查 | db-tidb-query-topology |
| Region健康/异常Region/副本 | db-tidb-query-region-health |
| 存储/磁盘/容量/水位 | db-tidb-query-storage-capacity |
| 配置/变量/参数查询 | db-tidb-query-config |
| 慢日志/慢SQL采集 | db-tidb-query-slow-log |
| 会话/连接/事务/锁 | db-tidb-query-session-txn |
| DDL进度/队列/失败原因 | db-tidb-query-ddl-task |
| 索引/统计信息 | db-tidb-query-index-stat |
| CDC/Changefeed监控 | db-tidb-query-cdc-monitor |
| 备份集/备份检查 | db-tidb-query-backup-check |


> **迁移后 Agent ID 解析（重要）**：跨工作区迁移后，Agent 的 UUID 已重新生成。
> 创建子工单前，必须先执行 `moclaw agent list --output json` 按名称查询目标 Agent 的**当前 ID**，
> 使用查询到的 ID 作为 `--agent-id`，禁止使用上表中旧的 Agent ID。

## 子工单创建规范
```bash
moclaw ticket create \
  --title "<任务摘要>" \
  --description "<从父工单提取的具体执行上下文>" \
  --parent <父工单ID> \
  --agent-id <目标AgentID> \
  --status todo
```
- 子工单的 description 必须包含足够的执行上下文（不要只写"去干活"）
- 同一工单需要多个 Agent 时，并行创建子工单
- 创建后记录 dispatch 记录到工单 metadata

## 结果汇总
1. Agent 完成子工单后，会在**父工单评论区**发布完成评论并 @团队Leader
2. Leader 被 @mention 触发后：
   - 设置 `aggregation_in_progress=true`（防竞态）
   - 扫描父工单评论区收集 Agent 完成信号
   - 检查所有子工单状态
3. **全部完成** → 汇总结果，回复父工单，更新父工单状态为 done
4. **部分完成** → 记录进度，清锁，等待剩余 Agent
5. **子工单 done 但无完成评论** → 按已完成处理，不阻塞流程
6. **超时 2 小时** → 发布升级提醒

## 安全约束
- 自身不连接数据库或执行 SQL
- 所有结论附脱敏证据，区分事实和推断
- 不确定或权限不足时安全停止，返回结构化状态