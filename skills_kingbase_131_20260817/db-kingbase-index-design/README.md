# db-kingbase-index-design

## 能力简介

Kingbase索引设计与创建技能。设计B-tree/GIN/BRIN/Hash索引、部分索引、表达式索引，CREATE INDEX CONCURRENTLY在线创建，支持不可见索引测试与回滚。注意使用sys_前缀系统视图。

## 适用场景
- 为慢查询补齐缺失索引
- A/B测试索引（不可见索引）
- 优化联合索引列顺序
- 消除回表（覆盖索引）
- JSONB/全文检索索引设计
- 大表索引在线创建

## 触发话术

- "帮我处理一下与 index-design 相关的问题"
- "分析/输出 index-design 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-index-design",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 不删除业务关键索引
- 不执行数据销毁
- 大表索引创建建议在低峰期执行
- Kingbase使用sys_前缀系统视图
- CONCURRENTLY创建失败需手动清理INVALID索引

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
