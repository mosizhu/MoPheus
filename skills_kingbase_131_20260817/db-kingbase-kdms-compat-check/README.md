# db-kingbase-kdms-compat-check

## 能力简介

基于 KDMS（金仓数据库迁移评估系统）的源库兼容性评估技能。指导通过 KDMS 非侵入式采集源库对象，生成《兼容性诊断报告》，解读兼容度、阻塞项与改造人天，支撑去 O/去 M 决策。

## 适用场景
- 迁移项目启动前的自动化评估（Oracle/MySQL/SQL Server/PostgreSQL 源）
- KDMS 评估报告的解读与指标分析
- 兼容性达标判定（Go/No-Go）与改造排期

## 触发话术
- "帮我处理一下与 kdms-compat-check 相关的问题"
- "分析/解读 KDMS 兼容性诊断报告，给出 Go/No-Go 结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |
| source_type | string | 否 | - | 源库类型 oracle/mysql/sqlserver/postgresql |
| kdms_report_path | string | 否 | - | KDMS 评估报告本地路径或采集包路径 |

## 输出示例

```json
{
  "skill": "db-kingbase-kdms-compat-check",
  "safe": true,
  "result": "报告指标解读 + 不兼容项归类 + 兼容度% + Go/No-Go 结论"
}
```

## 安全边界
- 仅指导 KDMS 评估方法论与报告解读，不执行安装与搬迁，不修改源/目标库

## 禁用场景
- 不执行 KDMS 软件安装部署
- 不执行 KDTS 数据搬迁
- 不修改源库或目标库
- 不启停实例

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
