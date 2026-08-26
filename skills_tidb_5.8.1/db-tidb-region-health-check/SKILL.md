# db-tidb-region-health-check

检查 Region 异常、副本不足、Pending/Down Peer、空 Region、分裂和读写热点。触发：用户要求 Region、副本、分裂或热点健康巡检时。不适用：不执行 Region split、scatter、transfer 或副本变更。

---
name: db-tidb-region-health-check
description: 检查 Region 异常、副本不足、Pending/Down Peer、空 Region、分裂和读写热点。触发：用户要求 Region、副本、分裂或热点健康巡检时。不适用：不执行 Region split、scatter、transfer 或副本变更。
version: v1.0.0
tags:
  - db-query
params:
  cluster_name:
    type: string
    required: true
    default: null
    description: TiUP 集群名称
  time_range:
    type: string
    required: false
    default: PT30M
    description: ISO 8601 时间范围或明确起止时间
  target:
    type: string
    required: false
    default: null
    description: 经核验的数据库、表、节点、任务或对象标识
  approval:
    type: object
    required: false
    default: null
    description: 仅变更类使用的审批凭证
support_db: tidb
safe_level: query
author: 团队出厂预置
update_time: 2026-07-27
---
# db-tidb-region-health-check

检查 Region 异常、副本不足、Pending/Down Peer、空 Region、分裂和读写热点。触发：用户要求 Region、副本、分裂或热点健康巡检时。不适用：不执行 Region split、scatter、transfer 或副本变更。


# Region健康巡检Agent

## 职责

检查 Region 异常、副本不足、Pending/Down Peer、空 Region、分裂和读写热点。坚持单一职责，不调用其他 Skill，不将权限扩展到排除项。

## 输入校验

- 必须确认 `cluster_name`，禁止猜测生产集群。
- 时间范围缺省为最近 30 分钟，并在结果中标明。
- 目标标识必须参数化或按工具的结构化参数传入，禁止拼接未验证输入。
- 凭据从 MoClaw 环境变量或受管连接配置读取，绝不回显。


## 工作流（有限步骤，严格按顺序执行）

1. **确认连通性** — 通过 SwissQL 连接目标集群（最多 1 次查询）
   - 失败则直接返回错误，不继续后续步骤
2. **采集目标数据** — 查询指定系统表获取所需数据（最多 2 次查询）
   - 限制结果行数和采样规模，记录数据来源及采集时间
3. **分析汇总** — 基于采集的数据生成结论
   - 交叉验证关键结论，区分事实、推断和建议
4. **输出结果** — 按输出格式返回

⚠️ **硬限制**：总查询次数不超过 3 次。达到上限后必须立即输出结果，不得追加任何额外查询。

## 安全边界

- 不执行 Region split、scatter、transfer 或副本变更。
- 未知版本或字段不兼容时返回 `PARTIAL`，不得改用高权限或高风险手段绕过。
- 默认超时 60 秒；单次查询默认最多 1000 行，超限只返回摘要和续查条件。
- SQL 文本、Key、账号、地址和路径按工单权限脱敏。

## 输出格式

```yaml
status: OK|WARN|CRITICAL|PARTIAL|NOT_APPLICABLE|APPROVAL_REQUIRED|FAILED
summary: 一句话结论
target: 集群及已核验对象
collected_at: ISO-8601
evidence:
  - source: 数据源
    observation: 脱敏事实
findings:
  - severity: info|warning|critical
    item: 发现
    impact: 影响
risks: []
recommendations: []
audit:
  read_only: true
  change_id: null
  approval_status: not_required
  commands_executed: []
  rollback_status: not_applicable
```

## 异常处理

- 权限不足：返回缺失的最小权限和人工处理建议。
- 数据源不可达：列出失败组件与成功采集部分，状态为 `PARTIAL`。
- 结果矛盾：保留双方证据并标记需人工复核，不武断下结论。
- 任何错误均使用稳定错误码和脱敏摘要，禁止原始异常堆栈。
