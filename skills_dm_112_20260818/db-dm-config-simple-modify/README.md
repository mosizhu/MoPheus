# db-dm-config-simple-modify

## 能力简介
达梦常规非核心配置轻量修改技能。核心能力：对运行时可改的非核心参数执行SP_SET_PARA_VALUE轻量修改，自动记录原值与回滚语句。适用场景：会话级/系统级轻量参数调整、日志阈值微调、临时性能参数变更。禁用场景：不修改需重启生效的核心参数（MEMORY_POOL/MAX_SESSIONS等）、不修改安全配置。

## 适用场景
会话级/系统级轻量参数调整、日志阈值微调、临时性能参数变更。

## 触发话术
- 「请对达梦实例执行达梦常规非核心配置轻量修改技能。核心能力：对运行时可改的非核」
- 「帮我做达梦常规非核心配置轻量修改技能。核心能力：对运行时可改的非核，实例地址 host:port」
- 「db-dm-config-simple-modify：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-config-simple-modify",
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
不修改需重启生效的核心参数（MEMORY_POOL/MAX_SESSIONS等）、不修改安全配置。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-modify）
