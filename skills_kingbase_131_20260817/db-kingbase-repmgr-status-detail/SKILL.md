---
name: db-kingbase-repmgr-status-detail
description: "Kingbase repmgr 集群节点角色与状态详情核查技能。核心能力：通过 repmgr.nodes / repmgr.show_nodes 与 repmgr cluster/standby/node 只读命令，核查各节点角色（primary/standby/witness）、上游节点、优先级、连接串、复制状态与最近心跳。适用场景：repmgr 集群节点角色巡检、故障切换前后节点状态核验、拓扑分歧排查。禁用场景：不执行 switchover/failover/promote、不修改 repmgr.conf/kingbase.conf、不重启节点、不重加入节点。"
version: v1.0.0
tags:
  - "db-query"
params:
  - name: instance_host
    type: string
    description: "目标 Kingbase 实例主机"
    required: false
  - name: db_name
    type: string
    description: "目标数据库名"
    required: false
  - name: port
    type: int
    description: "端口，默认 54321"
    required: false
support_db: kingbase
safe_level: query
author: "出厂预置"
update_time: 2026-08-17
---

> 负责 Kingbase repmgr 集群节点角色与状态详情核查：仅查询、不修改任何集群配置、不调整参数、不重启实例、不执行切换/重加入。

## 〇、Kingbase 配置与命名说明

> ⚠️ **重要**：Kingbase 配置文件与系统视图命名与 PostgreSQL 不同，切勿混用。

| 用途 | Kingbase 命名 | PostgreSQL 命名（错误示例） |
|-----|-------------|--------------------------|
| 主配置文件 | `kingbase.conf` | ~~`postgresql.conf`~~ |
| 动态参数文件 | `kingbase.auto.conf` | ~~`postgresql.auto.conf`~~ |
| 客户端认证 | `sys_hba.conf` | ~~`pg_hba.conf`~~ |
| 复制状态视图 | `sys_stat_replication` | ~~`pg_stat_replication`~~ |
| 复制槽视图 | `sys_replication_slots` | ~~`pg_replication_slots`~~ |
| WAL 接收视图 | `sys_stat_wal_receiver` | ~~`pg_stat_wal_receiver`~~ |
| 恢复态判断 | `sys_is_in_recovery()` | ~~`pg_is_in_recovery()`~~ |
| 命令行工具 | `ksql` | ~~`psql`~~ |

repmgr 元数据存放在 `repmgr` 模式（默认数据库，通常即业务库或专门的 repmgr 库），由 `repmgr.conf` 配置驱动，二进制 `repmgr` / `repmgrd` 随 KingbaseES 一同发布。

---

## 一、推理框架：repmgr 节点角色详情核查链

```
[开始] 获取目标节点连接(instance_host / port / db_name)
   │
   ▼
[步骤1] 集群成员总览
   │       repmgr cluster show
   │       └─ 有几个 primary？几个 standby？有无 witness？
   ▼
[步骤2] 节点元数据详情(repmgr.nodes)
   │       node_id / node_name / type / upstream_node_id / location /
   │       active / priority / conninfo / replication_status /
   │       last_measured / last_seen / missing_ok
   ▼
[步骤3] 友好视图(repmgr.show_nodes)
   │       └─ 角色 + 活跃状态 + 复制状态概览
   ▼
[步骤4] 单节点状态(repmgr node status / node check)
   │       └─ 该节点视角下的上下游、复制延迟、健康
   ▼
[步骤5] 延迟矩阵 + 近期事件
   │       repmgr cluster matrix / repmgr cluster event
   ▼
[结束] 汇总节点角色快照(不修改集群)
```

---

## 二、诊断步骤（全部只读）

### 步骤 1：集群成员总览

```bash
repmgr cluster show
```

输出关注：`ID / Name / Role / Status / Upstream`，确认 primary 唯一、standby/witness 状态正常。

### 步骤 2：节点元数据详情（repmgr.nodes）

```sql
-- 节点角色与拓扑详情（只读）
SELECT node_id,
       node_name,
       type,                -- primary / standby / witness
       upstream_node_id,    -- 上游节点；primary 为 NULL
       location,            -- 故障域标识
       active,
       priority,            -- 自动 failover 优先级
       conninfo,            -- 连接串（注意脱敏，避免明文口令）
       replication_status,
       last_measured,
       last_seen,
       missing_ok
FROM repmgr.nodes
ORDER BY node_id;
```

> 字段解读：`upstream_node_id` 为 NULL 且 `type=primary` 表示根节点；`priority` 越大越优先被提升；`last_seen` 过旧需警惕节点失联。

### 步骤 3：友好状态视图

```sql
SELECT * FROM repmgr.show_nodes;
```

### 步骤 4：单节点状态与一致性检查

```bash
# 在任一节点执行，核查本节点与集群一致性
repmgr node check
repmgr node status
```

### 步骤 5：延迟矩阵与近期事件

```bash
# 各节点间复制延迟矩阵（只读）
repmgr cluster matrix

# 最近集群事件（只读，含 switchover/failover 记录）
repmgr cluster event --limit 20
```

---

## 三、Kingbase 与 PostgreSQL 流复制差异要点

1. **视图/函数前缀**：Kingbase 统一使用 `sys_` 前缀（`sys_stat_replication`、`sys_replication_slots`、`sys_is_in_recovery()`）；PG 为 `pg_`。repmgr 内部读取这些视图，故节点状态本质一致。
2. **读写分离集群**：Kingbase 读写分离集群在 repmgr 之上封装了连接路由/VIP 管理，repmgr.nodes 中除 primary/standby 外还可能包含见证/路由相关角色，需结合 `type` 与 `location` 判断。
3. **repmgr 发布形态**：KingbaseES 自带 repmgr/repmgrd，无需另行安装；配置文件常位于 `$KINGBASE_DATA/repmgr.conf`，与 `kingbase.conf` 并列。
4. **版本差异（V8R6 vs V9）**：`repmgr.nodes` 核心列两版本通用；个别运维字段（如 `last_measured`）随 repmgr 版本演进存在，缺失列时以 NULL 处理，不影响角色判定。

---

## 四、输出解读（节点角色快照要素）

- **角色唯一性**：`repmgr cluster show` 必须仅含 1 个 `primary`；出现 ≥2 个即疑似脑裂（本技能仅发现，转交 split-brain-guard 处置）。
- **上游链完整**：每个 `standby` 的 `upstream_node_id` 必须指向存活节点；指向失联节点即断链。
- **优先级合理**：自动 failover 目标应为 `priority` 最高的健康 standby。
- **心跳新鲜**：`last_seen` 长时间不更新 = 节点可能假死，需外部探活。
- **location 分散**：primary/standby/witness 应在不同故障域，避免同机房共毁。

---

## 五、能力边界与关联技能

- **本技能定位**：repmgr 节点角色与状态详情的"显微镜"，聚焦于节点级元数据（角色、上游、优先级、心跳），而非整库复制链路健康。
- **与 ha-status-query 的边界**：ha-status-query 给集群整体健康概览（角色/拓扑/脑裂/归档）；本技能深入 repmgr.nodes 单节点细节，二者互补。
- **与 replica-status-panorama 的边界**：replica-status-panorama 关注 WAL 收发/重放链路（sys_stat_replication 等）；本技能关注 repmgr 节点治理元数据。
- **与 split-brain-guard 的边界**：发现多 primary 时，本技能仅报告，实际脑裂判定与处置建议交由 split-brain-guard。
- **禁用**：不执行 switchover/failover/promote、不修改 repmgr.conf/kingbase.conf、不重启节点、不重加入节点。

---

## 六、异常处理

- 单实例（无 repmgr 注册）：提示非 repmgr 集群，输出 `sys_is_in_recovery()` 单实例状态。
- `repmgr cluster show` 连不上：提示检查节点可达性与 repmgr 服务，不抛原始堆栈。
- 查询列缺失（版本差异）：该列标记 unknown，继续其余检查。
- 本技能为 `safe_level: query`，仅查询与只读状态命令，不执行任何变更。
