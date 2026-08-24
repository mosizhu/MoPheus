# Kingbase性能指标监控与告警查询

## 能力简介
本技能用于监控Kingbase性能指标与告警查询。支持实时QPS/TPS统计、连接数与线程数监控、Shared Buffer命中率监控、表缓存统计、临时文件与内存使用查询、告警阈值配置查看，帮助进行性能监控与资源管理。

## 适用场景
- 性能指标实时监控与巡检
- 资源使用率检查与瓶颈定位
- 告警规则查询与评估
- 故障应急指标采集

## 触发话术
- "查看Kingbase当前的QPS和连接数"
- "监控一下数据库的Buffer命中率和性能指标"
- "查看有哪些查询在等待事件"
- "查看 work_mem 和连接数相关配置，并给出优化建议"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| metric_type | string | 否 | | 指标类型：qps/tps/connection/buffer/memory |

## 输出示例
```
性能监控报告：
  - QPS(估算): 1250 queries/sec
  - TPS: 85 transactions/sec
  - 连接数: 45/200 (22.5%)
  - Shared Buffer命中率: 98.7%（正常）
  - 等待事件: IO/DataFileRead = 3个
  - 临时文件: 0个
  - work_mem: 4MB
```

## 安全边界
- 本技能安全等级为 query，仅做查询与监控，不执行任何参数变更（ALTER SYSTEM 等）
- 对内存、连接数等参数仅提供优化建议，由 DBA 在变更窗口实施
- 所有查询操作可追溯、可审计

## 禁用场景
- 不修改业务数据
- 不执行DDL操作
- 不修改任何参数（work_mem / maintenance_work_mem / 连接数等），仅查询与建议

## 版本记录

- 2026-07-24 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改：support_db 改 postgres、补 update_time、补本模块。
