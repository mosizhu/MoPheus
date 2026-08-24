# db-dm-data-simple-modify

## 能力简介
达梦数据轻量变更技能。核心能力：数据查询与分布探查、MERGE INTO实现UPSERT、批量UPDATE带WHERE+LIMIT、安全批量DELETE带WHERE+LIMIT、变更影响范围预估、事务控制方案。适用场景：数据核对、安全订正少量数据、UPSERT操作。禁用场景：不执行TRUNCATE/DROP、不执行无WHERE的UPDATE/DELETE、DELETE前必须确认备份。

## 适用场景
数据核对、安全订正少量数据、UPSERT操作。

## 触发话术
- 「请对达梦实例执行达梦数据轻量变更技能。核心能力：数据查询与分布探查、MERG」
- 「帮我做达梦数据轻量变更技能。核心能力：数据查询与分布探查、MERG，实例地址 host:port」
- 「db-dm-data-simple-modify：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-data-simple-modify",
  "instance": "<instance_host>:<instance_port>",
  "action": "<操作描述>",
  "affected": "<影响对象>",
  "rollback": "<回滚方式>",
  "status": "success"
}
```

## 安全边界
可控轻量变更（modify）：仅开放低风险常规运维操作，必须二次确认、可回滚、全程留痕；严禁破坏性高危操作。

## 禁用场景
不执行TRUNCATE/DROP、不执行无WHERE的UPDATE/DELETE、DELETE前必须确认备份。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
