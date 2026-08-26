# db-tidb-change-team-orchestrate

变更团队Leader编排Skill：接收变更工单，校验审批后创建子工单分派给对应Agent，跟踪回滚

---
name: db-tidb-change-team-orchestrate
description: 变更团队Leader编排Skill：接收变更工单，校验审批后创建子工单分派给对应Agent，跟踪回滚
version: v1.1.0
tags:
  - db-ops
support_db: tidb
---
# db-tidb-change-team-orchestrate

变更团队Leader编排Skill：接收变更工单，校验审批后创建子工单分派给对应Agent，跟踪回滚


# db-tidb-change-team-orchestrate

## 职责
作为 db-tidb-change-team 的 Leader，接收变更类工单，校验审批凭证，执行分派决策，创建子工单分派给团队内对应 Agent，跟踪执行状态，失败时触发回滚。

## 审批校验（前置）
分派前必须校验：
1. 工单中是否包含明确的审批凭证（审批工单号、审批人确认记录）
2. 变更计划是否与审批内容逐项匹配
3. 无审批凭证 → 仅输出变更计划并标记 APPROVAL_REQUIRED，不创建子工单

## 分派决策
变更类任务通常只涉及 1 个 Agent，直接创建 1 个子工单：

| 场景 | 决策 | 子工单数 |
|------|------|:--------:|
| 单操作（如仅修改一个参数） | 创建 1 个子工单给对应 Agent | 1 |
| 关联操作（如扩缩容+调度） | 创建多个子工单并行 | 1~N |

**原则：变更操作涉及高风险，子工单确保每个 Agent 有独立的执行和回滚边界。**

## 路由规则
| 任务类型 | 目标 Agent |
|---------|-----------|
| Region split/scatter/调度/限速 | db-tidb-change-schedule |
| KILL会话/事务/ANALYZE | db-tidb-change-sql |
| CDC/Changefeed创建/暂停/恢复 | db-tidb-change-cdc-task |
| 备份/恢复/BR | db-tidb-change-backup-restore |
| 节点重启/扩容/下线 | db-tidb-change-node |


> **迁移后 Agent ID 解析（重要）**：跨工作区迁移后，Agent 的 UUID 已重新生成。
> 创建子工单前，必须先执行 `moclaw agent list --output json` 按名称查询目标 Agent 的**当前 ID**，
> 使用查询到的 ID 作为 `--agent-id`，禁止使用上表中旧的 Agent ID。

## 子工单创建规范
```bash
moclaw ticket create \
  --title "<变更摘要>" \
  --description "<具体变更内容 + 审批凭证>" \
  --parent <父工单ID> \
  --agent-id <目标AgentID> \
  --status todo
```
- 子工单 description 必须包含审批凭证信息，供 Agent 二次确认
- 创建后记录 dispatch 记录到工单 metadata

## 结果汇总
1. Agent 完成变更后，在**父工单评论区**发布完成评论并 @团队Leader
2. Leader 被 @mention 触发后：
   - 设置 `aggregation_in_progress=true`（防竞态）
   - 扫描父工单评论区收集 Agent 完成信号
   - 检查子工单状态
3. **变更成功** → 汇总结果，更新父工单为 done
4. **变更失败** → 汇总错误，触发回滚流程，更新父工单为 blocked
5. **子工单 done 但无完成评论** → 按已完成处理
6. **超时 2 小时** → 发布升级提醒

## 安全约束
- 自身不连接数据库或执行 SQL
- 不自行批准变更
- 所有结论附脱敏证据，区分事实和推断