# db-kingbase-oracle-compat-check

## 能力简介

Oracle 迁移至 KingbaseES 的兼容性评估技能。检查兼容模式(compatible_mode)、Oracle 特有数据类型/对象（同义词、序列、包、PL/SQL 存储过程、物化视图、分区表）、NLS 参数与空值语义差异，输出兼容性风险清单与改造建议。

## 适用场景
- 去 Oracle 国产化替代前的兼容性评估
- PL/SQL 存储过程/函数/包的对象盘点
- 迁移改造量（人天）评估与 Go/No-Go 决策支撑
- 与 KDMS 自动化评估互补的手工核查

## 触发话术
- "帮我处理一下与 oracle-compat-check 相关的问题"
- "分析/输出 Oracle 迁移 Kingbase 的兼容性评估或风险清单"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |
| source_type | string | 否 | oracle | 源库类型，固定 oracle |
| source_version | string | 否 | - | 源 Oracle 版本，如 11g/12c/19c |

## 输出示例

```json
{
  "skill": "db-kingbase-oracle-compat-check",
  "safe": true,
  "result": "兼容性风险清单 + 类型映射表 + 改造量评估 + Go/No-Go 建议"
}
```

## 安全边界
- 仅输出只读评估与建议，不修改源库或目标库任何配置与数据

## 禁用场景
- 不执行结构迁移与数据搬迁
- 不修改源库或目标库任何配置
- 不启停实例
- 不破坏业务数据

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
