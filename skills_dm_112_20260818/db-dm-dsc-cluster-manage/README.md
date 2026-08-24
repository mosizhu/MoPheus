# db-dm-dsc-cluster-manage

## 能力简介
达梦DSC集群管理技能。核心能力：查询V$DSC_EP_INFO、V$ASM_DISK、V$ASM_DISKGROUP，获取DSC节点状态、共享存储(ASM)状态、集群投票盘、DSC配置。适用场景：DSC集群巡检、ASM存储状态检查、节点状态确认、DSC配置验证。禁用场景：不执行节点启停、不修改ASM配置、不执行投票盘操作。

## 适用场景
DSC集群巡检、ASM存储状态检查、节点状态确认、DSC配置验证。

## 触发话术
- 「请对达梦实例执行达梦DSC集群管理技能。核心能力：查询V$DSC_EP_IN」
- 「帮我做达梦DSC集群管理技能。核心能力：查询V$DSC_EP_IN，实例地址 host:port」
- 「db-dm-dsc-cluster-manage：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-dsc-cluster-manage",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不执行节点启停、不修改ASM配置、不执行投票盘操作。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
