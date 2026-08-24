# db-kingbase-repmgr-status-detail
## 能力简介
Kingbase repmgr 集群节点角色与状态详情核查技能。通过 repmgr.nodes / repmgr.show_nodes 元数据视图，以及 repmgr cluster show / node status / node check / cluster matrix / cluster event 等只读命令，深入核查每个节点的角色（primary/standby/witness）、上游节点、优先级、连接串、复制状态与最近心跳，输出节点级角色快照。仅查询，不修改集群。

## 适用场景
- repmgr 集群节点角色巡检与台账核对
- 故障切换前后节点状态细节核验（谁是新主、谁是上游、优先级是否如预期）
- 拓扑分歧/断链排查（upstream_node_id 指向失联节点）
- 自动 failover 候选优先级确认

## 触发话术
- "帮我看看 repmgr 集群里每个节点的角色和上游关系"
- "查一下 repmgr.nodes 里各节点的 priority 和 last_seen"
- "切换完了，确认下现在各节点的角色状态细节"
- "repmgr cluster show 之外，再给我节点级的元数据详情"

## 入参说明
- instance_host（string，选填）：目标 Kingbase 实例主机；建议提供集群任一可达节点。
- db_name（string，选填）：repmgr 元数据所在数据库名。
- port（int，选填）：实例端口，默认 54321。

## 输出示例
```
repmgr cluster show 摘要：
  ID=1 Name=node1 Role=primary Status=* running Upstream=
  ID=2 Name=node2 Role=standby Status= running Upstream=node1
  ID=3 Name=witness Role=witness Status= running Upstream=node1

repmgr.nodes 关键列：
  node_id=2 type=standby upstream_node_id=1 priority=100
  last_seen=2026-08-17 10:00:01 replication_status=streaming
结论：角色唯一、上游链完整、心跳新鲜，无断链。
```

## 安全边界
- 安全等级 `safe_level: query`：仅执行只读 SQL 与 repmgr 只读状态命令（cluster show / node status / node check / cluster matrix / cluster event）。
- 仅允许：SELECT 查询 repmgr.nodes / repmgr.show_nodes 等；上述只读 shell 命令。
- 不连接修改、不写库、不调整参数、不重启实例、不执行任何改集群状态的 repmgr 命令。

## 禁用场景
- 不执行 switchover / failover / promote 等角色切换
- 不修改 repmgr.conf / kingbase.conf 等配置文件
- 不重启 / 关闭数据库或操作系统实例
- 不执行 repmgr node rejoin 等重加入操作
- 不 kill / 终止任何进程

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
