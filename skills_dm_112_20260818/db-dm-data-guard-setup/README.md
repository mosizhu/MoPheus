# db-dm-data-guard-setup

## 能力简介
达梦数据守护搭建方案技能。核心能力：生成dmmal.ini、dmwatcher.ini、dmmonitor.ini配置、主备初始化、同步模式选择方案。适用场景：数据守护搭建规划、主备环境初始化、同步模式选型。禁用场景：不实际搭建数据守护、不修改实例配置、不启动守护进程，仅产出方案与步骤。

## 适用场景
数据守护搭建规划、主备环境初始化、同步模式选型。

## 触发话术
- 「请对达梦实例执行达梦数据守护搭建方案技能。核心能力：生成dmmal.ini、」
- 「帮我做达梦数据守护搭建方案技能。核心能力：生成dmmal.ini、，实例地址 host:port」
- 「db-dm-data-guard-setup：查询/处理达梦相关运维诉求」

## 入参说明
| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|---|---|---|---|---|
| instance_host | string | 是 |  | 达梦数据库实例地址（host:port） |

## 输出示例
```json
{
  "skill": "db-dm-data-guard-setup",
  "instance": "<instance_host>:<instance_port>",
  "status": "ok",
  "result": { "示例字段": "示例值" }
}
```

## 安全边界
只读安全（query）：仅采集与展示，不修改任何数据与配置，无业务影响。

## 禁用场景
不实际搭建数据守护、不修改实例配置、不启动守护进程，仅产出方案与步骤。

## 版本记录
- v1.0.0 | 2026-08-14 | 出厂预置标准化发布（support_db: dameng，tags: db-query）
