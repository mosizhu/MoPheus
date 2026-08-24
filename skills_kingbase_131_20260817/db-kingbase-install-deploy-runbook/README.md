# db-kingbase-install-deploy-runbook

## 能力简介

KingbaseES 安装部署运行手册生成技能。依据架构选型（单实例 / 流复制主备 / repmgr 集群 / 读写分离）输出标准化的安装、初始化、参数基线、集群搭建与启停步骤清单，仅输出步骤不执行。

## 适用场景
- 新环境部署规划与步骤核对
- 实施人员获取标准 runbook
- 灰度上线前的部署步骤预览

## 触发话术
- "帮我处理一下与 install-deploy-runbook 相关的问题"
- "输出一份 Kingbase 单实例/主备/repmgr 的安装部署 runbook 步骤"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |
| arch_type | string | 否 | - | 架构类型 单实例/主备/repmgr/读写分离 |
| data_dir | string | 否 | - | 数据目录路径 |

## 输出示例

```json
{
  "skill": "db-kingbase-install-deploy-runbook",
  "safe": true,
  "result": "标准部署 runbook 步骤清单（安装/初始化/集群搭建/启停），不含执行"
}
```

## 安全边界
- 仅输出部署步骤清单，不实际执行任何命令，不触达生产实例

## 禁用场景
- 不实际执行任何安装/初始化/启停命令
- 不修改系统配置
- 不创建用户与目录
- 不触达生产实例

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
