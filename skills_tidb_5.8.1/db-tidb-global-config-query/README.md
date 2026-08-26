# 全局变量配置查询Agent

## 能力简介

读取 TiDB 全局变量、组件配置、PD 调度配置并标注来源与生效范围。

## 适用场景

用户要求查询全局参数、组件配置或调度配置时。

## 触发话术

`对集群 cjctu 执行全局变量配置查询，范围最近 30 分钟，先给出证据和风险。`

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

不执行 SET GLOBAL、配置持久化或调度配置修改。默认超时 60 秒，查询默认最多 1000 行；不兼容或证据不足时返回 `PARTIAL`。

## 版本记录

- `v1.0.0`（2026-07-27）：TiDB 出厂预置首版。
