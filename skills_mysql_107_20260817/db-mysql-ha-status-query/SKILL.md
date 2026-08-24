---
name: "db-mysql-ha-status-query"
description: "用于查询 MySQL 高可用集群的运行状态，覆盖 MGR 组成员与角色、主从复制拓扑、脑裂（多数派）检测、故障转移后状态确认，以及 MHA/Orchestrator 的状态检查。适用场景：当用户需要巡检高可用集群健康度、查看当前主库与成员状态、确认脑裂风险或故障切换后状态时触发。禁用场景：本技能为只读查询，严禁执行任何故障转移、主从切换、修改集群或复制配置、启停 MGR/MHA/Orchestrator 服务等写操作，仅输出查询结果与状态评估，不调用其他 Skill。"
version: "v1.0.0"
tags: db-query
params:
  - name: "instance_host"
    type: "string"
    required: true
    default: ""
    desc: "MySQL实例地址（host:port）"
  - name: "instance_port"
    type: "integer"
    required: false
    default: 3306
    desc: "MySQL实例端口"
  - name: "ha_type"
    type: "string"
    required: false
    default: ""
    desc: "HA类型：mgr/mha/orchestrator（可选，不填表示自动识别）"
support_db: mysql
safe_level: "query"
author: "出厂预置"
update_time: "2026-07-24"
---

# MySQL 高可用集群状态查询

> 本技能为集群级 HA 状态只读查询，轻量化、通用化、不依赖其他 Skill，仅产出查询结果与健康评估。

## 核心能力
- 查询 MySQL 高可用集群运行状态：MGR 成员/角色、主从复制拓扑、脑裂多数派检测、故障切换后状态、MHA/Orchestrator 状态。

## 适用场景
- 高可用集群健康度巡检与状态监控。
- 查看当前主库与成员角色、复制拓扑。
- 确认脑裂风险（在线成员是否满足多数派）。
- 故障转移或切换后的状态确认与验证。

## 禁用场景 / 安全边界
- 不执行故障转移、主从切换、优雅切换等写操作。
- 不修改集群或复制配置，不启停 MGR/MHA/Orchestrator 服务。
- 不调用其他 Skill，仅按需手动触发，仅做只读查询。

## 执行逻辑（只读查询步骤）
1. 根据 ha_type 选择对应查询路径（mgr / mha / orchestrator / 主从复制），未指定时按实例实际架构识别。
2. 执行对应查询命令，采集成员、角色、线程、延迟、多数派等数据。
3. 对采集结果做健康度判定（如在线成员是否过半、是否存在 RECOVERING/ERROR 状态）。
4. 输出结构化状态结果。

## 一、MGR 状态查询
```sql
-- 查看组成员与角色
SELECT member_id, member_host, member_port, member_state, member_role
FROM performance_schema.replication_group_members;

-- 查看复制连接状态（延迟/已应用事务）
SELECT * FROM performance_schema.replication_connection_status;

-- 查看应用器状态
SELECT * FROM performance_schema.replication_applier_status;

-- 查看组成员统计（冲突/回放信息）
SELECT * FROM performance_schema.replication_group_member_stats;

-- 脑裂多数派检测：在线成员是否过半
SELECT COUNT(*) AS online_members
FROM performance_schema.replication_group_members
WHERE member_state = 'ONLINE';
```

## 二、主从复制拓扑查询
```sql
-- 查看复制线程与延迟、主库信息
SHOW REPLICA STATUS\G

-- 查看复制连接配置
SELECT * FROM performance_schema.replication_connection_configuration;
```

## 三、MHA 状态检查（只读探测）
```bash
# 检查 Manager 运行状态
masterha_check_status --conf=/etc/mha/app1.cnf

# 检查 SSH 互通（安全探测，不修改）
masterha_check_ssh --conf=/etc/mha/app1.cnf

# 检查复制状态
masterha_check_repl --conf=/etc/mha/app1.cnf
```

## 四、Orchestrator 查询（只读）
```bash
# 查看集群拓扑
orchestrator-client -c topology -i <cluster_alias>

# 查看实例状态
orchestrator-client -c status -i <instance>
```

## 五、故障切换后状态确认
```sql
-- 确认新主（PRIMARY）与成员状态
SELECT member_host, member_port, member_state, member_role
FROM performance_schema.replication_group_members
ORDER BY member_role DESC;

-- 确认各从库复制已恢复追平
SHOW REPLICA STATUS\G
```

## 异常处理
- 实例不可达：返回「无法连接 instance_host，请检查网络/实例状态」友好提示，不暴露原始报错栈。
- ha_type 不匹配：尝试自动识别架构，识别失败则提示用户明确 ha_type。
- 查询结果异常（如成员状态非 ONLINE）：在输出中明确标注风险，不自动修复。

## 输出格式
结构化、可解析、可渲染的状态结果，示例：
```
[HA类型] MGR
[成员状态]
| member_host | member_port | member_state | member_role |
| 192.168.1.10 | 3306 | ONLINE | PRIMARY |
| 192.168.1.11 | 3306 | ONLINE | SECONDARY |
| 192.168.1.12 | 3306 | RECOVERING | SECONDARY |

[脑裂检测] 在线成员 2/3，满足多数派，无脑裂风险。
[健康评估] 1 个成员处于 RECOVERING，建议观察复制恢复进度。
```
