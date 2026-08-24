# MySQL高可用集群状态查询 说明文档

## 能力简介
本技能负责 MySQL 高可用集群的只读状态查询与监控。支持 MGR 成员状态与角色查询、MHA 状态检查、Orchestrator 拓扑查询、主从复制拓扑查看、脑裂检测查询以及故障转移后状态确认。仅输出查询结果与健康评估，不执行任何写操作。

## 适用场景
- 高可用集群状态监控与巡检。
- MGR/MHA/Orchestrator 拓扑与成员状态查询。
- 脑裂检测与集群健康评估。
- 故障转移或切换后状态确认与验证。

## 触发话术
- "查看 MGR 集群成员状态"
- "检查 MHA Manager 运行状态"
- "查询主从复制拓扑和脑裂情况"
- "切换后确认一下新主和从库状态"

## 入参说明

| 参数名 | 类型 | 必填 | 默认值 | 说明 |
|--------|------|------|--------|------|
| instance_host | string | 是 | | MySQL实例地址（host:port） |
| instance_port | integer | 否 | 3306 | MySQL实例端口 |
| ha_type | string | 否 | | HA类型：mgr/mha/orchestrator（可选，不填自动识别） |

## 输出示例
```
[HA类型] MGR
[成员状态]
| member_host | member_port | member_state | member_role |
| 192.168.1.10 | 3306 | ONLINE | PRIMARY |
| 192.168.1.11 | 3306 | ONLINE | SECONDARY |
| 192.168.1.12 | 3306 | RECOVERING | SECONDARY |

[脑裂检测] 在线成员 2/3，满足多数派，无脑裂风险。
```

## 安全边界
- 本技能安全等级为 query（只读安全），仅执行查询，不做任何变更。
- 不修改集群或复制配置，不启停任何服务。
- 异常时返回友好提示，不暴露原始报错栈，所有查询可追溯、可审计。

## 禁用场景
- 不执行故障转移、主从切换操作。
- 不修改集群配置、复制配置。
- 不启停 MGR/MHA/Orchestrator 服务。
- 不调用其他 Skill。

## 版本记录
- v1.0.0（2026-07-24）：统一 safe_level=query、tags=db-query；删除原 modify 变更段；收敛 description；补 update_time。
