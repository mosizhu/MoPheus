# db-kingbase-rw-splitting

## 能力简介

Kingbase读写分离与读扩展设计顾问技能。核心能力：依据读写比设计读写分离与读扩展方案，对比sys_repmgr/Patroni/HAProxy路由、读亲和、负载均衡、一致性策略（延迟感知/强制主库）。

## 适用场景

- 读压力大需要扩展读能力
- 规划读写分离架构
- 选择读路由方案与中间件
- 一致性策略设计
- 读负载均衡规划

## 触发话术

- "帮我处理一下与 rw-splitting 相关的问题"
- "分析/输出 rw-splitting 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-rw-splitting",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景

- 不部署或配置任何中间件（HAProxy/PgPool/Patroni）
- 不修改路由规则与连接策略
- 不修改实例配置参数
- 不执行主从切换
- 仅产出设计方案与对比建议
- 具体中间件部署由运维按方案执行

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
