---
name: db-kingbase-switchover-runbook
description: "Kingbase 计划内 switchover（主备切换）操作手册与就绪核查技能。核心能力：输出标准化 switchover 操作步骤、前置检查清单与切换后验证清单，并运行只读查询评估集群是否具备切换条件；仅展示实际切换命令，绝不自动执行。适用场景：计划内主备切换演练、维护窗口切换准备、切换步骤复核。禁用场景：不自动执行 repmgr standby switchover、不修改集群配置、不重启节点、不执行任何写操作。"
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

> 负责 Kingbase 计划内 switchover 操作手册生成与就绪核查：运行只读预检/验证查询，输出标准化步骤清单；**仅展示**实际切换命令，绝不自动执行。

## 〇、Kingbase 配置与命令说明

> ⚠️ **命名差异**：配置文件为 `kingbase.conf` / `repmgr.conf`，命令行工具为 `ksql` / `repmgr`，系统视图为 `sys_` 前缀。与 PostgreSQL 的 `postgresql.conf` / `psql` / `pg_` 不同。

| 用途 | Kingbase | PostgreSQL |
|-----|---------|-----------|
| 主配置 | `kingbase.conf` | `postgresql.conf` |
| repmgr 配置 | `repmgr.conf` | 同 |
| 切换命令 | `repmgr standby switchover` | 同 |
| 恢复态判断 | `sys_is_in_recovery()` | `pg_is_in_recovery()` |
| 复制发送视图 | `sys_stat_replication` | `pg_stat_replication` |

---

## 一、推理框架：switchover 手册与就绪核查链

```
[开始] 获取目标集群连接(instance_host / port / db_name)
   │
   ▼
[阶段A] 就绪预检(只读查询，判断"能不能切")
   │       1) repmgr cluster show: 拓扑健康、唯一 primary
   │       2) sys_stat_replication: 各 standby streaming、低延迟
   │       3) repmgr witness show: 仲裁健康(若启用)
   │       4) 长事务/锁检查: 无阻塞切换的会话
   │       5) 应用侧: 可摘流量 / VIP 可漂移
   ▼
[阶段B] 输出操作手册(仅展示命令，不执行)
   │       逐条步骤 + 每条的"人工执行命令" + "预期结果"
   ▼
[阶段C] 切换后验证(只读查询，判断"切成功没")
   │       新主 sys_is_in_recovery()=f、旧主成 standby streaming、VIP 生效
   ▼
[结束] 输出 runbook + 就绪结论 + 验证清单(不自动切换)
```

> **红线**：本技能所有"实际切换命令"仅以文本形式出现、标注【需人工执行】，技能本身绝不调用 `repmgr standby switchover` 或任何 repmgr 改状态命令。

---

## 二、阶段 A：就绪预检（只读，可运行）

```bash
# 1) 拓扑健康、唯一 primary
repmgr cluster show

# 2) 各 standby 发送状态与延迟(在主库执行)
ksql -c "SELECT application_name, state, sync_state,
                sys_wal_lsn_diff(sent_lsn, replay_lsn) AS replay_lag_bytes,
                replay_lag
         FROM sys_stat_replication ORDER BY application_name;"

# 3) 仲裁健康(若启用 repmgr witness)
repmgr witness show

# 4) 长事务/锁检查(避免切换卡在等待)
ksql -c "SELECT pid, state, wait_event_type, query
         FROM sys_stat_activity
         WHERE state <> 'idle' AND pid <> pg_backend_pid()
         ORDER BY query_start LIMIT 20;"

# 5) 确认应用可摘流量(业务侧操作，技能仅提示)
```

**就绪判定**：拓扑健康、所有 standby `state=streaming` 且 `replay_lag` < 阈值（建议 < 30s）、仲裁可用、无长事务阻塞、应用可摘流量 → 具备切换条件。

---

## 三、阶段 B：标准化操作手册（仅展示，不执行）

> 以下命令以手册形式呈现，标注【需人工执行】。技能不调用它们。

```
── Kingbase 计划内 Switchover 操作手册 ──────────────────────
[0] 开启维护窗口，通知相关方，暂停应用写入/摘流量
[1] 原主 flush，确保目标备库完全追平：
        ksql -c "SELECT sys_switch_wal();"   # 强制切段，促备库追平(人工)
[2] 在【目标备库】执行切换(需人工执行)：
        repmgr standby switchover -f <repmgr.conf> --siblings-follow
[3] 验证新主：
        ksql -c "SELECT sys_is_in_recovery();"   # 期望 f(新主)
[4] 验证旧主已自动转为 standby 并 streaming：
        repmgr cluster show   # 旧主 Role=standby Status=running
[5] 漂移 VIP / 切换连接路由(读写分离集群还需更新路由)
[6] 应用恢复写入，观察无报错
[7] 终态确认：
        repmgr cluster show   # 唯一 primary、拓扑健康
──────────────────────────────────────────────────────────
```

---

## 四、阶段 C：切换后验证（只读，可运行）

```bash
# 新主角色
ksql -c "SELECT sys_is_in_recovery() AS is_standby;"   # 期望 f

# 终态拓扑
repmgr cluster show

# 新主发送侧(应看到原主作为 standby streaming)
ksql -c "SELECT application_name, state, sync_state
         FROM sys_stat_replication;"

# 复制槽健康(无堆积)
ksql -c "SELECT slot_name, active,
                sys_wal_lsn_diff(sys_current_wal_lsn(), restart_lsn) AS retained
         FROM sys_replication_slots;"
```

---

## 五、回滚与异常处置说明

- **本技能不自动切换**，故不存在技能侧回滚动作。若人工执行切换失败：
  1. **禁止强制 promote 双主**：出现分歧时，优先 fencing 可疑节点，交由 split-brain-guard 研判。
  2. 失败节点以 standby 身份重加入：`repmgr node rejoin`（人工、维护窗口执行）。
  3. 记录 RTO/RPO 影响，更新 runbook。
- 预检不通过时：技能仅输出"不具备切换条件 + 阻塞项清单"，不进入切换步骤。

---

## 六、Kingbase 与 PostgreSQL 差异要点

1. **命令同名、配置前缀不同**：`repmgr standby switchover` 命令本身与 PG 一致；但依赖 `kingbase.conf` + `repmgr.conf`，且读写分离集群需在切换后同步更新连接路由/VIP。
2. **系统视图前缀**：就绪预检中所有状态查询使用 `sys_` 前缀（`sys_stat_replication`、`sys_is_in_recovery()`、`sys_stat_activity`）。
3. **版本差异**：V8R6/V9 的 `repmgr standby switchover` 行为一致；V9 的 `sys_stat_activity` 列更全，长事务检查两版本通用。

---

## 七、能力边界与关联技能

- **与 ha-switch-plan 的边界**：ha-switch-plan 负责"设计/编排切换方案"（场景化方案）；本技能负责"生成可执行的操作手册 + 运行就绪/验证只读检查"，是方案落地的步骤清单。
- **与 ha-status-query / repmgr-status-detail 的边界**：切换前后状态确认可借助二者；本技能聚焦切换流程本身。
- **与 split-brain-guard 的边界**：若校验发现多 primary，立即转交 split-brain-guard，本技能不处置。
- **禁用**：不自动执行 `repmgr standby switchover`、不修改 kingbase.conf/repmgr.conf、不重启、不执行任何写操作/DDL。

---

## 八、异常处理

- 预检发现延迟过大/仲裁缺失：输出"不具备切换条件"，列出阻塞项，不展示切换步骤。
- 只读查询失败：提示检查连接与权限，不抛堆栈。
- 本技能为 `safe_level: query`，仅运行只读查询与生成手册文本。
