# db-kingbase-data-archive-design

## 能力简介

Kingbase数据归档与冷热分离方案设计技能。核心能力：设计归档策略（定时/触发式）、分区交换归档（DETACH PARTITION）、冷热分层存储、大表瘦身路线，评估对查询与备份的影响。

## 适用场景

- 历史订单/日志等大表膨胀
- 查询变慢、备份窗口过长
- 需冷热分离的合规要求
- 大表瘦身规划

## 触发话术

- "帮我处理一下与 data-archive-design 相关的问题"
- "分析/输出 data-archive-design 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-data-archive-design",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不执行 DELETE/PURGE 等数据删除操作
- 不执行分区交换（DETACH/ATTACH）写操作
- 不删除业务数据
- 不修改表结构
- 分库分表路由设计不在本技能范围
- 不连接数据库执行DDL

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
