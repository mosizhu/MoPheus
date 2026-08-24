# db-kingbase-split-brain-plan

## 能力简介

Kingbase高可用脑裂防护方案技能。覆盖quorum判定、witness/etcd仲裁节点设计、repmgr/Patroni防脑裂机制、fencing决策，产出防护方案与决策步骤。注意Kingbase使用sys_前缀系统视图。

## 适用场景
- 高可用集群脑裂防护规划
- 网络抖动后集群状态核验
- 多主冲突排查
- 切换后唯一主库确认
- 仲裁配置审查与优化

## 触发话术

- "帮我处理一下与 split-brain-plan 相关的问题"
- "分析/输出 split-brain-plan 的方案或结论"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | - | Kingbase实例地址 |
| instance_port | integer | 否 | 54321 | Kingbase实例端口 |
| database_name | string | 否 | - | 数据库名称（可选） |

## 输出示例

```json
{
  "skill": "db-kingbase-split-brain-plan",
  "safe": true,
  "result": "结构化输出（依据技能能力返回查询/分析/方案结论）"
}
```

## 安全边界

- 仅输出分析/方案，不实际执行变更或高危操作，不破坏业务数据

## 禁用场景
- 不实际执行隔离/fencing
- 不重启实例
- 不操作网络与电源设备
- 仅产出防护方案与决策步骤
- 脑裂恢复操作需运维人工授权执行
- Kingbase使用sys_前缀系统视图与工具名

## 版本记录
- 2026-08-17 按《Moclaw 数据库出厂预置 Skill 标准化建设》标准化整改补齐 8 模块与元数据。
