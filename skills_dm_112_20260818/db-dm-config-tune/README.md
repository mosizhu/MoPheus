# db-dm-config-tune

## 能力简介
达梦数据库参数调优方案生成与落地技能（可控轻量变更）。核心能力：根据负载画像生成调优方案（MEMORY_POOL/MAX_SESSIONS/BUFFER_POOL/HJ_BUF_SIZE等），使用ALTER SYSTEM SET或修改dm.ini，内置变更前检查清单与回滚方案。适用场景：实例参数调优、容量扩容后参数调整。禁用场景：不修改核心破坏性参数、不执行DROP/TRUNCATE；仅限低风险参数。

## 适用场景
实例参数调优、容量扩容后参数调整。

## 触发话术
- 「请对达梦实例执行达梦数据库参数调优方案生成与落地技能（可控轻量变更）。核心能」
- 「帮我做达梦数据库参数调优方案生成与落地技能（可控轻量变更）。核心能，实例地址 host:port」
- 「db-dm-config-tune：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址 |
| workload_profile | string | 是 |  | 负载画像：oltp_high_concurrency / olap_analytics / mixed / default |

## 输出示例
```json
{
  "skill": "db-dm-config-tune",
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
不修改核心破坏性参数、不执行DROP/TRUNCATE；仅限低风险参数。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
