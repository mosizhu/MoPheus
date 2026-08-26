# TiCDC任务操作Agent

## 能力简介

在审批后创建、暂停、恢复 Changefeed 或修改过滤规则。

## 适用场景

用户提交明确 TiCDC 任务操作且具备有效审批和回滚方案时。

## 触发话术

`对集群 cjctu 执行TiCDC任务操作，范围最近 30 分钟，先给出证据和风险。`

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

不删除 Changefeed，不跳过不兼容事件，不泄露下游凭据。默认超时 60 秒，查询默认最多 1000 行；不兼容或证据不足时返回 `PARTIAL`。

## 版本记录

- `v1.0.0`（2026-07-27）：TiDB 出厂预置首版。
