# 集群拓扑巡检Agent

## 能力简介

检查 PD、TiDB、TiKV、TiFlash、TiCDC 节点的角色、版本、地址、存活和离线状态。

## 适用场景

用户要求拓扑、节点状态、组件存活或版本巡检时。

## 触发话术

`对集群 cjctu 执行集群拓扑巡检，范围最近 30 分钟，先给出证据和风险。`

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

不执行重启、扩缩容、下线、配置修改或调度操作。默认超时 60 秒，查询默认最多 1000 行；不兼容或证据不足时返回 `PARTIAL`。

## 版本记录

- `v1.0.0`（2026-07-27）：TiDB 出厂预置首版。
