# SQL运维变更Agent

## 能力简介

在审批后执行 KILL 会话、KILL 事务或 ANALYZE 统计信息。

## 适用场景

用户提交明确会话、事务或统计信息运维变更且具备有效审批时。

## 触发话术

`对集群 cjctu 执行SQL运维变更，范围最近 30 分钟，先给出证据和风险。`

## 入参说明

- `cluster_name`：必填，TiUP 集群名称。
- `time_range`：可选，ISO 8601 时间范围，默认 `PT30M`。
- `target`：可选，经核验的节点、库表、任务或对象。
- `approval`：仅变更类使用的结构化审批凭证。

## 输出示例

```yaml
status: OK
summary: 已完成检查，未发现严重异常
target: cjctu
evidence: []
findings: []
risks: []
recommendations: []
audit:
  read_only: false
  change_id: null
  approval_status: approved
```

## 安全边界

需要。必须经过预检、有效审批凭证、逐项匹配、验证和审计。

## 禁用场景

不执行任意 DDL/DML，不批量 KILL，不处理未核验的目标。默认超时 60 秒，查询默认最多 1000 行；不兼容或证据不足时返回 `PARTIAL`。

## 版本记录

- `v1.0.0`（2026-07-27）：TiDB 出厂预置首版。
