# db-kingbase-mysql-compat-check

## 能力简介

MySQL 迁移至 KingbaseES 的兼容性评估技能。盘点 MySQL 特有对象（AUTO_INCREMENT、存储引擎、字符集、ENUM/SET、触发器、存储过程）与语法差异，给出类型映射与改造建议。

## 适用场景
- 去 MySQL 国产化替代前的兼容性评估
- 表结构差异分析与类型映射核对
- 迁移改造量（人天）评估与 Go/No-Go 决策支撑
- 与 KDMS 自动化评估互补的手工核查

## 触发话术
- "帮我处理一下与 mysql-compat-check 相关的问题"
- "分析/输出 MySQL 迁移 Kingbase 的兼容性评估或差异清单"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 否 | - | 目标 Kingbase 实例主机 |
| db_name | string | 否 | - | 目标数据库名 |
| port | int | 否 | 54321 | Kingbase 实例端口 |
| source_type | string | 否 | mysql | 源库类型，固定 mysql |
| source_version | string | 否 | - | 源 MySQL 版本，如 5.7/8.0 |

## 输出示例

```json
{
  "skill": "db-kingbase-mysql-compat-check",
  "safe": true,
  "result": "对象盘点结果 + 类型映射表 + 语法差异清单 + 改造量评估"
}
```

## 安全边界
- 仅输出只读评估与建议，不修改源库或目标库任何配置与数据

## 禁用场景
- 不执行结构迁移与数据搬迁
- 不修改源库或目标库配置
- 不启停实例
- 不破坏业务数据

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
