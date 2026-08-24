# db-kingbase-witness-status-query
## 能力简介
Kingbase repmgr 仲裁（witness）节点状态查询技能。通过 repmgr witness show 与 repmgr.nodes 核查 witness 节点的存在性、健康度、故障域位置（location）及其对自动选主仲裁的支撑；对采用 etcd/raft 外部仲裁的读写分离集群，额外核查 etcd 健康。评估 witness 不可用时的脑裂风险。仅查询，不部署或移除 witness。

## 适用场景
- repmgr witness / 外部仲裁节点定期健康检查
- 自动故障转移前的仲裁就绪确认
- witness 失联或同故障域导致仲裁失效的排查
- 读写分离集群 etcd/raft 仲裁健康巡检

## 触发话术
- "帮我查下 repmgr 的 witness 节点还健康吗"
- "自动 failover 前确认下仲裁节点状态"
- "我们的集群用 etcd 做仲裁，帮我看下 etcd 健康"
- "witness 和主库是不是在同一故障域"

## 入参说明
- instance_host（string，选填）：目标 Kingbase 集群任一可达节点主机（witness 节点优先）。
- db_name（string，选填）：repmgr 元数据所在数据库名。
- port（int，选填）：实例端口，默认 54321。

## 输出示例
```
witness 存在性: repmgr.nodes type='witness' → node3 (location=az-c)
witness 健康   : repmgr witness show → status=running, last_seen 新鲜
主库视角       : repmgr cluster show → witness 列为健康
外部仲裁(etcd) : etcdctl endpoint health → 3/3 healthy
结论: 仲裁健康、跨故障域，自动 failover 仲裁就绪，脑裂风险低。
```

## 安全边界
- 安全等级 `safe_level: query`：仅执行只读 SQL 与只读状态命令（repmgr witness show / cluster show / node check、etcdctl endpoint health/status）。
- 不写库、不改参数、不重启、不部署/移除 witness、不执行 failover/promote。

## 禁用场景
- 不部署 / 移除 witness 节点
- 不执行 failover / promote 等角色切换
- 不修改 repmgr.conf / kingbase.conf
- 不重启 / 关闭实例或操作系统
- 不 kill / 终止任何进程
- 不执行任何写操作 / DDL / DML / 赋权

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
