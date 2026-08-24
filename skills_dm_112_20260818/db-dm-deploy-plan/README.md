# db-dm-deploy-plan

## 能力简介
达梦标准部署方案与检查清单技能。覆盖RPM/Docker安装、目录规划、dm.ini配置基线、实例初始化（dminit）、MAL配置、数据守护搭建、部署后检查清单。

## 适用场景
达梦标准部署方案与检查清单技能。覆盖RPM/Docker安装、目录规划、dm.ini配置基线、实例初始化（dminit）、MAL配置、数据守护搭建、部署后检查清单。

## 触发话术
- 「请对达梦实例执行达梦标准部署方案与检查清单技能。覆盖RPM/Docker安装」
- 「帮我做达梦标准部署方案与检查清单技能。覆盖RPM/Docker安装，实例地址 host:port」
- 「db-dm-deploy-plan：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 目标达梦实例地址 |

## 输出示例
```json
{
  "skill": "db-dm-deploy-plan",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
只读查询类技能：仅采集与展示，不执行任何写操作、不修改配置、不破坏业务数据。

## 版本记录
- v1.0.0 | 2026-08-15 | 出厂预置标准化发布（support_db: dameng，tags: db-ops）
