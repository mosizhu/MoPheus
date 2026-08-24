# db-kingbase-dr-drill-plan

## 能力简介

Kingbase容灾切换演练方案技能。覆盖流复制主备切换演练、repmgr failover演练、应用连接切换（VIP/路由）、业务验证与回退步骤，产出故障注入、切换执行、业务验证与回退的步骤序列与演练SOP。注意Kingbase使用sys_前缀系统视图。

## 适用场景
- 容灾演练规划
- 故障注入测试（主节点宕机/网络分区/机房级故障）
- 流复制主备切换验证
- repmgr故障转移演练
- 容灾SLA（RTO/RPO）验证

## 触发话术

- "帮我处理一下与 dr-drill-plan 相关的问题"
- "分析/输出 dr-drill-plan 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-dr-drill-plan",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 不实际注入故障
- 不执行容灾切换
- 不操作生产流量
- 不修改线上架构
- 仅产出演练方案与步骤，由运维在维护窗口执行
- Kingbase使用sys_前缀系统视图与工具名

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
