# 备份集巡检Agent

## 能力简介

检查 BR 全量与日志备份清单、元数据完整性、时间范围、大小和可恢复点。

## 适用场景

用户要求历史备份、完整性、备份时间或恢复点查询时。

## 触发话术

`对集群 cjctu 执行备份集巡检，范围最近 30 分钟，先给出证据和风险。`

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

不发起备份恢复，不删除、搬迁或覆盖备份集。默认超时 60 秒，查询默认最多 1000 行；不兼容或证据不足时返回 `PARTIAL`。

## 版本记录

- `v1.0.0`（2026-07-27）：TiDB 出厂预置首版。
