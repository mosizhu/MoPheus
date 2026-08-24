# db-kingbase-sql-rewrite

## 能力简介

Kingbase SQL审查与重写技能。检查SELECT *、隐式类型转换、LIKE前导%、列上函数、缺失WHERE等SQL规范问题，生成优化后的SQL文本。注意Kingbase的Oracle兼容模式特性。

## 适用场景
- 开发提交SQL前的合规审查
- 性能敏感SQL的等价重写建议
- 索引友好改写
- Oracle兼容模式迁移后的SQL适配

## 触发话术

- "帮我处理一下与 sql-rewrite 相关的问题"
- "分析/输出 sql-rewrite 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-sql-rewrite",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 仅产出改写后的SQL文本与建议
- 不连接数据库执行
- 不创建/删除索引
- 不改表结构、不修改数据
- Kingbase使用sys_前缀系统视图

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
