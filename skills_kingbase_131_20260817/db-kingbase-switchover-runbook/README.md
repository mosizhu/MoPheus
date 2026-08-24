# db-kingbase-switchover-runbook
## 能力简介
Kingbase 计划内 switchover（主备切换）操作手册生成与就绪核查技能。运行只读查询评估集群是否具备切换条件（拓扑健康、备库低延迟、仲裁可用、无长事务阻塞），并输出标准化 switchover 操作步骤清单与切换后验证清单；实际切换命令仅以文本形式展示、标注"需人工执行"，技能绝不自动执行。

## 适用场景
- 计划内主备切换前的就绪核查与步骤复核
- 维护窗口切换演练的操作手册生成
- 切换流程标准化、双人复核（避免漏步/错序）
- 切换后终态验证清单输出

## 触发话术
- "帮我生成一份 Kingbase 主备切换的操作手册"
- "切换前帮我跑一遍就绪检查，看能不能切"
- "把 switchover 的标准步骤列出来，含每一步预期结果"
- "切换完了，给我一份切换后验证清单"

## 入参说明
- instance_host（string，选填）：目标 Kingbase 集群任一可达节点主机。
- db_name（string，选填）：repmgr 元数据所在数据库名。
- port（int，选填）：实例端口，默认 54321。

## 输出示例
```
【就绪预检】
  repmgr cluster show     : 唯一 primary(node1)，node2 streaming ✓
  sys_stat_replication    : replay_lag=3s < 30s ✓
  repmgr witness show     : witness 健康 ✓
  长事务                  : 无阻塞 ✓
  → 结论：具备切换条件

【操作手册(摘要，实际命令需人工执行)】
  [2] 目标备库: repmgr standby switchover -f <repmgr.conf> --siblings-follow
  [3] 验证新主: SELECT sys_is_in_recovery(); 期望 f
  [7] 终态: repmgr cluster show

【切换后验证】sys_is_in_recovery()=f、旧主 standby streaming、VIP 生效
```

## 安全边界
- 安全等级 `safe_level: query`：仅运行只读 SQL 与 repmgr 只读状态命令（cluster show / witness show / node check），并生成手册文本。
- 实际切换命令仅以文本展示，技能不调用、不执行。
- 不写库、不改参数、不重启、不执行任何 repmgr 改状态命令。

## 禁用场景
- 不自动执行 repmgr standby switchover / failover / promote
- 不修改 kingbase.conf / repmgr.conf
- 不重启 / 关闭实例
- 不执行任何 DDL / DML / 赋权 / 参数调整
- 不 kill / 终止进程

## 版本记录
- v1.0.0 (2026-08-17) 初始版本
