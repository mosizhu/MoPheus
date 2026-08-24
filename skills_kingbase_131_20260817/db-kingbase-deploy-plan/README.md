# db-kingbase-deploy-plan

## 能力简介

Kingbase标准部署方案与检查清单技能。覆盖RPM/Docker安装、目录规划、kingbase.conf基线、initdb初始化、sys_hba.conf配置、部署后检查清单。依据操作系统与版本生成标准部署方案。

## 适用场景
- 新实例标准化部署规划
- 容器化部署评估
- 目录与参数基线统一
- 部署后验收检查
- 信创环境适配评估

## 触发话术

- "帮我处理一下与 deploy-plan 相关的问题"
- "分析/输出 deploy-plan 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-deploy-plan",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 不直接执行安装命令
- 不修改现有实例配置
- 不自动初始化数据目录
- 仅输出方案与检查清单，由运维按流程执行
- Kingbase使用sys_前缀系统视图与配置文件名

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
