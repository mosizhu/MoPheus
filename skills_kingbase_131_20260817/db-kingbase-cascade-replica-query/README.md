# db-kingbase-cascade-replica-query
## 能力简介
Kingbase 级联备库（cascading standby）拓扑与状态查询技能。通过 repmgr.nodes 的 upstream_node_id 识别级联链路（standby 的上游是另一个 standby 而非 primary），并逐跳核查 WAL 接收/重放进度与复制延迟，评估多跳延迟叠加与断链风险。仅查询，不修改复制配置。

## 适用场景
- 级联复制架构（primary → 中间 standby → 级联 standby）拓扑巡检
- 级联备库延迟定位（多跳延迟叠加导致 RPO 放大）
- 中间 standby 故障导致级联节点成"孤儿"的断链排查
- 读写分离集群中只读节点以级联方式挂载时的链路核查

## 触发话术
- "我们的备库是级联挂载的，帮我看下级联链路通不通"
- "查一下哪个 standby 的上游是另一个 standby"
- "级联备库延迟为什么这么大，逐跳帮我量一下"
- "中间 standby 宕了，下面级联节点是不是断了"

## 入参说明
- instance_host（string，选填）：目标 Kingbase 实例主机；建议提供集群多个节点以逐跳核查。
- db_name（string，选填）：repmgr 元数据所在数据库名。
- port（int，选填）：实例端口，默认 54321。

## 输出示例
```
级联拓扑识别：
  node2(standby) upstream=node1(primary)        —— 直接备
  node3(standby) upstream=node2(standby)        —— 级联备 ★

逐跳延迟：
  primary→node2 : replay_lag=2s
  node2→node3   : 接收滞后=4s (sys_stat_wal_receiver.conninfo 指向 node2)
  总延迟(多跳叠加) ≈ 6s  —— 健康
风险提示：node2 为级联链路单点，宕机将致 node3 孤儿。
```

## 安全边界
- 安全等级 `safe_level: query`：仅执行只读 SQL（sys_stat_wal_receiver、sys_stat_replication、sys_is_in_recovery()、repmgr.nodes 等）与 repmgr 只读状态命令。
- 仅允许查询复制链路状态，不写库、不调参、不重启、不切换。

## 禁用场景
- 不调整 wal_level / max_wal_senders / synchronous_standby_names 等复制参数
- 不执行 switchover / failover / promote
- 不重启 / 关闭实例
- 不以 repmgr standby clone 重建或重加入备库
- 不 kill / 终止任何进程

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
