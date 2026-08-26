# 工单总控调度Agent

## 能力简介

接收工单、识别意图与风险、拆解任务、分派专职 Agent、串联审批并汇总结果。

## 适用场景

用户提交数据库工单或跨多个专职 Agent 的复合任务时。

## 触发话术

`对集群 cjctu 执行工单总控调度，范围最近 30 分钟，先给出证据和风险。`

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
  read_only: true
  change_id: null
  approval_status: not_required
```

## 安全边界

不需要；本 Skill 严格只读。

## 禁用场景

自身禁止连接数据库、执行 SQL、TiUP、CDC、BR、PD API 或主机命令。默认超时 60 秒，查询默认最多 1000 行；不兼容或证据不足时返回 `PARTIAL`。

## 版本记录

- `v1.0.0`（2026-07-27）：TiDB 出厂预置首版。
