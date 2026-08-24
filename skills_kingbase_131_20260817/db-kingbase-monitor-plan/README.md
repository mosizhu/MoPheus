# db-kingbase-monitor-plan

## 能力简介

Kingbase监控平台搭建方案技能。根据场景生成监控平台搭建方案——Prometheus+Grafana部署架构、kingbase_exporter配置、仪表盘（QPS/连接/缓存命中/复制延迟/慢查询/WAL）、数据源与告警规则接入。注意Kingbase使用sys_前缀系统视图。

## 适用场景
- 新建/补齐Kingbase监控体系
- Prometheus+Grafana快速接入
- 自建监控平台规划
- 告警规则配置与调优

## 触发话术

- "帮我处理一下与 monitor-plan 相关的问题"
- "分析/输出 monitor-plan 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-monitor-plan",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 不直接部署监控组件
- 不修改被监控实例配置
- 仅产出部署方案与配置模板
- 告警阈值需根据实际业务调优
- Kingbase使用sys_前缀系统视图

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
