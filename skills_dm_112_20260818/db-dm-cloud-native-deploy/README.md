# db-dm-cloud-native-deploy

## 能力简介
达梦云原生部署方案技能（只读方案）。核心能力：生成K8s容器化部署方案、DSC集群容器化、多机房容灾部署建议。适用场景：K8s容器化部署规划、DSC on K8s、多机房容灾。禁用场景：不实际部署、不修改配置，仅产出方案与步骤。

## 适用场景
K8s容器化部署规划、DSC on K8s、多机房容灾。

## 触发话术
- 「请对达梦实例执行达梦云原生部署方案技能（只读方案）。核心能力：生成K8s容器」
- 「帮我做达梦云原生部署方案技能（只读方案）。核心能力：生成K8s容器，实例地址 host:port」
- 「db-dm-cloud-native-deploy：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-cloud-native-deploy",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不实际部署、不修改配置，仅产出方案与步骤。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-ops）
