# db-kingbase-replication-setup-plan

## 能力简介

Kingbase流复制搭建方案生成技能。核心能力：生成sys_basebackup命令、主库sys_hba.conf配置、备库kingbase.conf standby配置、复制槽创建、启动序列，含同步vs异步模式选择。

## 适用场景

- 规划在主库与备库之间搭建流复制
- 选择同步或异步复制模式
- 生成标准化流复制部署命令
- 容灾备库搭建规划

## 触发话术

- "帮我处理一下与 replication-setup-plan 相关的问题"
- "分析/输出 replication-setup-plan 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-replication-setup-plan",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不实际执行复制搭建
- 不修改线上实例配置
- 不启动复制线程
- 不创建真实复制账号
- 仅产出方案与命令步骤
- 由 DBA 按方案在维护窗口执行

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
