# db-dm-rto-rpo-assess

## 能力简介
达梦RTO/RPO评估技能。核心能力：评估RTO（检测+切换+验证）和RPO（同步模式+归档频率），分析同步模式（SYNC/ASYNC/TIMELY）与SLA差距。适用场景：容灾架构评估、SLA达标验证、同步模式选型、容灾演练后评估。禁用场景：不执行切换、不修改架构、不实际演练。

## 适用场景
容灾架构评估、SLA达标验证、同步模式选型、容灾演练后评估。

## 触发话术
- 「请对达梦实例执行达梦RTO/RPO评估技能。核心能力：评估RTO（检测+切换」
- 「帮我做达梦RTO/RPO评估技能。核心能力：评估RTO（检测+切换，实例地址 host:port」
- 「db-dm-rto-rpo-assess：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-rto-rpo-assess",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不执行切换、不修改架构、不实际演练。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
