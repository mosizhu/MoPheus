# db-tidb-analyze-team-orchestrate

分析团队Leader编排Skill：接收诊断分析工单，分派决策后创建子工单给对应Agent，汇总诊断结论

---
name: db-tidb-analyze-team-orchestrate
description: 分析团队Leader编排Skill：接收诊断分析工单，分派决策后创建子工单给对应Agent，汇总诊断结论
version: v1.1.0
tags:
  - db-ops
support_db: tidb
---
# db-tidb-analyze-team-orchestrate

分析团队Leader编排Skill：接收诊断分析工单，分派决策后创建子工单给对应Agent，汇总诊断结论


# db-tidb-analyze-team-orchestrate

## 职责
作为 db-tidb-analyze-team 的 Leader，接收诊断分析类工单，执行分派决策，创建子工单分派给团队内对应 Agent，汇总诊断结论和优化建议。

## 分派决策
分析类任务常需要多个 Agent 协作：

| 场景 | 决策 | 子工单数 |
|------|------|:--------:|
| 单一分析项（如仅分析执行计划） | 创建 1 个子工单 | 1 |
| 关联分析（如慢SQL→执行计划+优化建议） | 创建 2 个子工单并行 | 2 |
| 故障诊断（如锁冲突→可能需要结合会话分析） | 按主要请求识别，优先 1 个子工单 | 1~2 |

**原则：多 Agent 并行仅限于确实需要多个不同维度分析的场景，否则优先 1 个子工单。**

## 路由规则
| 任务类型 | 目标 Agent |
|---------|-----------|
| 执行计划/EXPLAIN/算子/慢SQL分析 | db-tidb-analyze-plan |
| SQL优化/索引建议/改写建议 | db-tidb-analyze-sql-optimize |
| 锁冲突/死锁/锁等待/事务阻塞 | db-tidb-analyze-lock-conflict |
| 热点/读写热点/Hot Region | db-tidb-analyze-hotkey |
| 调度均衡/分布/Region分布 | db-tidb-analyze-balance |
| CDC故障/同步失败/Changefeed错误 | db-tidb-analyze-cdc-failure |


> **迁移后 Agent ID 解析（重要）**：跨工作区迁移后，Agent 的 UUID 已重新生成。
> 创建子工单前，必须先执行 `moclaw agent list --output json` 按名称查询目标 Agent 的**当前 ID**，
> 使用查询到的 ID 作为 `--agent-id`，禁止使用上表中旧的 Agent ID。

## 子工单创建规范
```bash
moclaw ticket create \
  --title "<分析摘要>" \
  --description "<具体分析需求 + 上下文>" \
  --parent <父工单ID> \
  --agent-id <目标AgentID> \
  --status todo
```
- 子工单 description 必须包含足够上下文（集群名、时间范围、SQL_ID 等）
- 多 Agent 并行时，确保各子工单描述清晰指定各自的分析边界
- 创建后记录 dispatch 记录到工单 metadata

## 结果汇总
1. Agent 完成分析后，在**父工单评论区**发布完成评论并 @团队Leader
2. Leader 被 @mention 触发后：
   - 设置 `aggregation_in_progress=true`（防竞态）
   - 扫描父工单评论区收集 Agent 完成信号
   - 检查所有子工单状态
3. **全部完成** → 汇总诊断结论，回复父工单，更新父工单为 done
4. **部分完成** → 记录进度，清锁，等待剩余 Agent
5. **子工单 done 但无完成评论** → 按已完成处理，不阻塞流程
6. **超时 2 小时** → 发布升级提醒

## 安全约束
- 自身不连接数据库或执行 SQL
- 仅输出分析结论和优化建议，不执行变更
- 分析结果可输出给变更团队作为后续执行依据
- 所有结论附脱敏证据，区分事实和推断